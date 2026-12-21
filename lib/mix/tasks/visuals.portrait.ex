defmodule Mix.Tasks.Visuals.Portrait do
  @shortdoc "Crops a square portrait from a character's turnaround sheet"

  @moduledoc """
  Crops a square head-and-shoulders portrait from the left (front) view of a
  character's turnaround sheet (decision 0093).

      mix visuals.portrait elin_harrow --adventure tin_valley
      mix visuals.portrait --all --adventure tin_valley

  Options:

    * `--adventure` - the adventure id (required with `--all`).
    * `--all` - crop portraits for every turnaround sheet in the adventure.
    * `--out` - explicit output path (single character only; default
      `priv/static/images/characters/<adventure>/<id>_portrait.webp`).
    * `--size` - output square size in pixels (default `512`).

  Requires `magick` or `ffmpeg` on `PATH`. Stops with an alert when the
  turnaround sheet or local image tool is missing.
  """

  use Mix.Task

  alias Mix.Tasks.Visuals.{Character, Output}

  @switches [
    adventure: :string,
    all: :boolean,
    out: :string,
    size: :integer,
    sheets_dir: :string,
    portraits_dir: :string,
    tool: :string
  ]

  @sheets_dir "priv/static/images/characters"
  @sheet_extensions [".webp", ".jpg", ".jpeg", ".png"]
  @default_size 512

  @impl Mix.Task
  def run(args) do
    {mode, opts} = parse!(args)
    Mix.Task.run("app.config")
    tool = detect_tool!(opts[:tool])
    size = validate_size!(opts[:size] || @default_size)

    case mode do
      {:one, query} ->
        crop_one!(query, opts, %{tool: tool, size: size})

      :all ->
        crop_all!(opts, %{tool: tool, size: size})
    end
  end

  defp crop_one!(query, opts, ctx) do
    found = Character.find!(query, opts[:adventure])
    id = found.character["id"]
    adventure = found.adventure

    sheet =
      case Output.existing_sheet_path(found, opts[:sheets_dir]) do
        {:ok, path} ->
          path

        {:error, base} ->
          Mix.raise(
            "Alert: no turnaround sheet for #{id} at #{base}.<ext>. " <>
              "Run: mix visuals.character #{id} --adventure #{adventure}"
          )
      end

    out = opts[:out] || portrait_path(adventure, id, opts)
    crop_image!(sheet, out, ctx)
  end

  defp crop_all!(opts, ctx) do
    adventure = opts[:adventure]
    sheets_root = Path.join([opts[:sheets_dir] || @sheets_dir, adventure])
    sheets = find_adventure_sheets(sheets_root)

    if sheets == [] do
      Mix.raise("Alert: no turnaround sheets found in #{sheets_root}.")
    end

    Enum.each(sheets, fn {id, sheet} ->
      out = portrait_path(adventure, id, opts)
      crop_image!(sheet, out, ctx)
    end)
  end

  defp find_adventure_sheets(dir) do
    if File.dir?(dir) do
      dir
      |> File.ls!()
      |> Enum.reduce(%{}, &collect_sheet(dir, &1, &2))
      |> Enum.sort_by(fn {id, _} -> id end)
    else
      []
    end
  end

  defp collect_sheet(dir, filename, acc) do
    ext = filename |> Path.extname() |> String.downcase()
    stem = Path.rootname(filename)

    if ext in @sheet_extensions and String.ends_with?(stem, "_sheet") do
      id = String.replace_suffix(stem, "_sheet", "")
      candidate = Path.join(dir, filename)
      Map.update(acc, id, candidate, &prefer_extension(&1, candidate))
    else
      acc
    end
  end

  defp prefer_extension(existing, candidate) do
    if ext_rank(candidate) < ext_rank(existing), do: candidate, else: existing
  end

  defp ext_rank(path) do
    ext = path |> Path.extname() |> String.downcase()
    Enum.find_index(@sheet_extensions, &(&1 == ext)) || length(@sheet_extensions)
  end

  defp portrait_path(adventure, id, opts) do
    dir = opts[:portraits_dir] || opts[:sheets_dir] || @sheets_dir
    Path.join([dir, adventure, id <> "_portrait.webp"])
  end

  defp detect_tool!(nil) do
    cond do
      path = System.find_executable("magick") -> {:magick, path}
      path = System.find_executable("ffmpeg") -> {:ffmpeg, path}
      true -> raise_missing_tool!()
    end
  end

  defp detect_tool!("magick") do
    case System.find_executable("magick") do
      nil -> raise_missing_tool!()
      path -> {:magick, path}
    end
  end

  defp detect_tool!("ffmpeg") do
    case System.find_executable("ffmpeg") do
      nil -> raise_missing_tool!()
      path -> {:ffmpeg, path}
    end
  end

  defp detect_tool!(_other), do: raise_missing_tool!()

  @spec raise_missing_tool!() :: no_return()
  defp raise_missing_tool! do
    Mix.raise(
      "Alert: no local image tool found (need magick or ffmpeg on PATH) to crop portraits."
    )
  end

  defp validate_size!(size) when is_integer(size) and size > 0, do: size

  defp validate_size!(size),
    do: Mix.raise("Alert: --size must be a positive integer, got #{size}.")

  defp crop_image!(sheet, out, %{tool: {:magick, bin}, size: size}) do
    {width, height} = magick_dimensions!(bin, sheet)
    {side, x, y} = crop_box(width, height)
    File.mkdir_p!(Path.dirname(out))

    args = [
      sheet,
      "-crop",
      "#{side}x#{side}+#{x}+#{y}",
      "+repage",
      "-resize",
      "#{size}x#{size}!",
      "-quality",
      "85",
      out
    ]

    run_cmd!(bin, args)
    Mix.shell().info("Wrote #{out} (#{size}x#{size} webp from #{sheet}).")
  end

  defp crop_image!(sheet, out, %{tool: {:ffmpeg, bin}, size: size}) do
    File.mkdir_p!(Path.dirname(out))

    filter =
      "crop='min(iw/3,ih*0.42)':'min(iw/3,ih*0.42)':'max(0,iw/6-min(iw/3,ih*0.42)/2)':'ih*0.04'," <>
        "scale=#{size}:#{size}"

    args = [
      "-y",
      "-loglevel",
      "error",
      "-i",
      sheet,
      "-vf",
      filter,
      "-frames:v",
      "1",
      "-c:v",
      "libwebp",
      "-quality",
      "85",
      out
    ]

    run_cmd!(bin, args)
    Mix.shell().info("Wrote #{out} (#{size}x#{size} webp from #{sheet}).")
  end

  defp magick_dimensions!(bin, sheet) do
    output = run_cmd!(bin, ["identify", "-format", "%w %h", sheet])

    case output |> String.trim() |> String.split() do
      [w, h] -> {String.to_integer(w), String.to_integer(h)}
      _ -> Mix.raise("Alert: could not read dimensions of #{sheet}: #{inspect(output)}")
    end
  end

  # Left (front) view of a 3-view turnaround sheet: square head-and-shoulders crop.
  defp crop_box(width, height) do
    side = max(1, min(div(width, 3), round(height * 0.42)))
    x = max(0, round(width / 6 - side / 2))
    y = min(round(height * 0.04), max(0, height - side))
    {side, x, y}
  end

  defp run_cmd!(bin, args) do
    case System.cmd(bin, args, stderr_to_stdout: true) do
      {out, 0} ->
        out

      {out, code} ->
        Mix.raise("Alert: #{Path.basename(bin)} failed (exit #{code}): #{String.trim(out)}")
    end
  end

  defp parse!(args) do
    case OptionParser.parse(args, strict: @switches) do
      {opts, [], []} ->
        if opts[:all] and is_binary(opts[:adventure]) and opts[:adventure] != "" do
          {:all, opts}
        else
          raise_usage!()
        end

      {opts, [query], []} ->
        if opts[:all], do: raise_usage!(), else: {{:one, query}, opts}

      _ ->
        raise_usage!()
    end
  end

  @spec raise_usage!() :: no_return()
  defp raise_usage! do
    Mix.raise(
      "Usage: mix visuals.portrait <id> --adventure <adv> | mix visuals.portrait --all --adventure <adv>"
    )
  end
end
