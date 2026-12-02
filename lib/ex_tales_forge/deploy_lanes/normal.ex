defmodule TalesForge.DeployLanes.Normal do
  @moduledoc """
  The **normal** deploy lane ships a merge to production by itself
  (Fredrik, 2026-12-02: "my merge is the approval"): after green CI on `main`,
  `deploy-lanes.yml` deploys it through `production-security`, smokes
  production and rolls back on failure. This module is the two checks that
  decide whether a normal merge ships that way. Both look at everything
  production would get (`deployed/production`..the merge), not only the last
  merge.

    1. **Something to ship.** At least one changed file is not under `docs/`
       or `test/` and is not a Markdown file. A docs-only merge (and the
       rolling code-health PR) does not start a production deploy.
    2. **Package guard (Fredrik, 2026-11-23).** The dependencies are unchanged
       except for version changes of existing Hex packages (majors included).
       An added or removed package, or a git or other non-hex ref (in
       `mix.lock` or in the deps of `mix.exs`), is not shipped by itself: it
       stays on Fredrik's list and he starts the deploy.

  Plain Elixir standard library only: the workflow loads this with `elixir`
  (`.github/scripts/normal_lane.exs`, no deps, no compile). It reuses
  `TalesForge.DeployLanes.Security` for the lock.

      iex> TalesForge.DeployLanes.Normal.ships_something?(["docs/a.md", "test/a_test.exs", "README.md"])
      false
      iex> TalesForge.DeployLanes.Normal.ships_something?(["docs/a.md", "lib/a.ex"])
      true
  """

  alias TalesForge.DeployLanes.Security

  @typedoc "Both sides of the dependency files and the files changed since production."
  @type input :: %{
          files: [String.t()],
          old_lock: String.t() | nil,
          new_lock: String.t() | nil,
          old_mix_exs: String.t() | nil,
          new_mix_exs: String.t() | nil
        }

  @typedoc "`ship` is true when the normal lane deploys; `reasons` explains a false."
  @type result :: %{ship: boolean(), reasons: [String.t()]}

  @doc "Runs both checks. `reasons` is empty when `ship` is true."
  @spec check(input()) :: result()
  def check(input) do
    reasons =
      Enum.reject(
        [nothing_to_ship(input.files) | package_reasons(input)],
        &is_nil/1
      )

    %{ship: reasons == [], reasons: reasons}
  end

  @doc "True when some changed file is not docs, tests or Markdown."
  @spec ships_something?([String.t()]) :: boolean()
  def ships_something?(files), do: Enum.any?(files, &runtime_file?/1)

  defp runtime_file?("docs/" <> _), do: false
  defp runtime_file?("test/" <> _), do: false
  defp runtime_file?(path), do: not String.ends_with?(path, ".md")

  defp nothing_to_ship(files) do
    if ships_something?(files),
      do: nil,
      else: "Only docs, tests or Markdown changed since production: nothing to deploy."
  end

  defp package_reasons(%{old_lock: old, new_lock: new} = input)
       when is_binary(old) and is_binary(new) do
    lock =
      try do
        bad = old |> Security.lock_changes(new) |> Enum.reject(&Security.existing_hex_change?/1)

        if bad == [],
          do: nil,
          else:
            "Package guard: " <>
              Security.describe_changes(bad) <>
              " Added or removed packages " <>
              "and git or other refs stay on a founder's list."
      rescue
        ArgumentError -> "Package guard: `mix.lock` could not be parsed."
      end

    [lock, mix_exs_reason(input.old_mix_exs, input.new_mix_exs)]
  end

  defp package_reasons(_input), do: ["Package guard: `mix.lock` is missing on one side."]

  defp mix_exs_reason(old, new) when is_binary(old) and is_binary(new) do
    added = MapSet.difference(deps(new), deps(old))
    removed = MapSet.difference(deps(old), deps(new))
    refs = MapSet.difference(non_hex_lines(new), non_hex_lines(old))

    cond do
      MapSet.size(added) + MapSet.size(removed) > 0 ->
        "Package guard: deps in `mix.exs` added (#{join(added)}) or removed (#{join(removed)})."

      MapSet.size(refs) > 0 ->
        "Package guard: a git, path or other non-hex ref was added in `mix.exs`."

      true ->
        nil
    end
  end

  defp mix_exs_reason(_old, _new), do: "Package guard: `mix.exs` is missing on one side."

  # `{:name,` at the start of a line. Wider than the deps list on purpose: a
  # false hit only keeps a deploy on a founder's list.
  defp deps(text) do
    ~r/^\s*\{:([a-z0-9_]+),/m
    |> Regex.scan(text, capture: :all_but_first)
    |> MapSet.new(fn [name] -> name end)
  end

  defp non_hex_lines(text) do
    text
    |> String.split("\n")
    |> Enum.filter(&Regex.match?(~r/\b(git|github|path|repo|organization):/, &1))
    |> MapSet.new(&String.trim/1)
  end

  defp join(set), do: set |> Enum.sort() |> Enum.join(", ")

  @doc """
  Entry point of `.github/scripts/normal_lane.exs`:

      elixir .github/scripts/normal_lane.exs --sha <merge sha> --production <sha production runs>

  Writes `ship=true|false` to `$GITHUB_OUTPUT` and the reasons to
  `$GITHUB_STEP_SUMMARY` and stdout. Any error (an unknown production commit,
  a production commit that is not an ancestor, a failing `git`) is `ship=false`,
  so the merge waits for a founder.
  """
  @spec main([String.t()]) :: :ok
  def main(argv) do
    {opts, _rest, _invalid} =
      OptionParser.parse(argv, strict: [sha: :string, production: :string])

    result = decide(opts[:sha], String.trim(opts[:production] || ""))
    emit(result)
  end

  defp decide(sha, production) when is_binary(sha) and production != "" do
    with {_, 0} <- git(["merge-base", "--is-ancestor", production, sha]),
         {files, 0} <- git(["diff", "--name-only", "--no-renames", production, sha]) do
      check(%{
        files: String.split(files, "\n", trim: true),
        old_lock: show(production, "mix.lock"),
        new_lock: show(sha, "mix.lock"),
        old_mix_exs: show(production, "mix.exs"),
        new_mix_exs: show(sha, "mix.exs")
      })
    else
      _ -> held("Production's commit is not an ancestor of this merge (or git failed).")
    end
  end

  defp decide(_sha, _production),
    do: held("Production's commit is unknown (no `deployed/production` tag).")

  defp held(reason), do: %{ship: false, reasons: [reason]}

  defp show(rev, path) do
    case git(["show", "#{rev}:#{path}"]) do
      {text, 0} -> text
      _ -> nil
    end
  end

  defp emit(%{ship: ship, reasons: reasons}) do
    markdown =
      if ship,
        do:
          "### Normal lane: ships by itself\n\nThe package guard passed and there is code to ship.\n",
        else:
          "### Normal lane: waits for a founder\n\n" <>
            Enum.map_join(reasons, "\n", &"- #{&1}") <>
            "\n\nStart it by hand: `gh workflow run deploy-production.yml -f sha=<sha>`.\n"

    IO.puts(markdown)
    append_env("GITHUB_OUTPUT", "ship=#{ship}\n")
    append_env("GITHUB_STEP_SUMMARY", markdown)
  end

  defp append_env(var, text) do
    case System.get_env(var) do
      nil -> :ok
      "" -> :ok
      path -> File.write!(path, text, [:append])
    end
  end

  defp git(args), do: System.cmd("git", args, stderr_to_stdout: true)
end
