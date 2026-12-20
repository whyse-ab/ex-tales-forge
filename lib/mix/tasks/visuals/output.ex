defmodule Mix.Tasks.Visuals.Output do
  @moduledoc false

  alias TalesForge.AI.Image

  @sheets_dir "priv/static/images/characters"
  @sheet_extensions [".png", ".jpg", ".jpeg", ".webp"]
  @mime_extensions %{
    "image/jpeg" => ".jpg",
    "image/png" => ".png",
    "image/webp" => ".webp"
  }
  @matching_extensions %{
    "image/jpeg" => [".jpg", ".jpeg"],
    "image/png" => [".png"],
    "image/webp" => [".webp"]
  }

  @type target :: String.t() | {:explicit, String.t()} | {:default, String.t()}

  @spec sheet_base_path(map(), String.t() | nil) :: String.t()
  def sheet_base_path(%{adventure: adventure, character: c}, dir \\ nil),
    do: Path.join([dir || @sheets_dir, adventure, c["id"] <> "_sheet"])

  @spec existing_sheet_path(map(), String.t() | nil) :: {:ok, String.t()} | {:error, String.t()}
  def existing_sheet_path(found, dir \\ nil) do
    base = sheet_base_path(found, dir)
    candidates = Enum.map(@sheet_extensions, &(base <> &1))

    case Enum.find(candidates, &File.exists?/1) do
      nil -> {:error, base}
      path -> {:ok, path}
    end
  end

  @spec display_out(String.t() | nil, String.t()) :: String.t()
  def display_out(nil, base), do: base <> ".<ext>"
  def display_out(out, _base), do: out

  @spec target(String.t() | nil, String.t()) :: target()
  def target(nil, base), do: {:default, base}
  def target(out, _base), do: {:explicit, out}

  @spec extension_for_mime(String.t()) :: String.t()
  def extension_for_mime(mime), do: Map.get(@mime_extensions, mime, ".png")

  @spec generate!(String.t(), target(), keyword()) :: :ok
  def generate!(prompt, target, opts) do
    {:ok, _} = Application.ensure_all_started(:req)

    case Image.generate(prompt, opts) do
      {:ok, image} ->
        out = resolve_out_path(target, image.mime)
        File.mkdir_p!(Path.dirname(out))
        File.write!(out, image.bytes)
        Mix.shell().info("Wrote #{out} (#{image.mime}, #{image.elapsed_ms} ms).")

      {:error, reason} ->
        Mix.raise("Alert: the image call failed: #{inspect(reason)}")
    end
  end

  defp resolve_out_path({:default, base}, mime), do: base <> extension_for_mime(mime)

  defp resolve_out_path({:explicit, path}, mime) do
    warn_if_extension_mismatch(path, mime)
    path
  end

  defp resolve_out_path(path, mime) when is_binary(path),
    do: resolve_out_path({:explicit, path}, mime)

  defp warn_if_extension_mismatch(path, mime) do
    expected = Map.get(@matching_extensions, mime, [])
    actual = path |> Path.extname() |> String.downcase()

    if expected != [] and actual not in expected do
      ext_label = if actual == "", do: "no extension", else: actual

      Mix.shell().error(
        "Warning: #{path} has #{ext_label}, but the returned image is #{mime} " <>
          "(expected #{extension_for_mime(mime)})."
      )
    end
  end
end
