defmodule Mix.Tasks.Health.Check.Specs do
  @moduledoc """
  The public functions of `lib/` that lack a `@spec` or a `@doc`, read from
  the AST of each file, one entry per name and arity. The health ratchet
  (`Mix.Tasks.Health.Check`) compares them with the base: a public function
  that is missing either and is not on the base's list fails the build, so
  every new or renamed public function follows `docs/coding-standards.md`
  while the older ones are backfilled. The base's list is the baseline, so
  it can only shrink.

  Skipped: `@impl` callbacks (the behaviour gives their spec and doc), files
  on the `[admin]` list of `.github/deploy-lanes.txt` (lighter gates), and a
  `@doc` for functions of a `@moduledoc false` module, which ExDoc hides. A
  `@doc false` counts as a doc.
  """

  alias Mix.Tasks.Health.Check.Params
  alias TalesForge.DeployLanes

  @typedoc "One function that lacks a spec, a doc or both."
  @type entry :: %{String.t() => String.t() | [String.t()]}

  @doc "Each public function of the non-admin `.ex` files under `dir` that lacks a spec or a doc, sorted."
  @spec collect(Path.t()) :: [entry()]
  def collect(dir \\ "lib") do
    lanes = DeployLanes.load()

    "#{dir}/**/*.ex"
    |> Path.wildcard()
    |> Enum.reject(&DeployLanes.admin?(lanes, &1))
    |> Enum.flat_map(fn file -> file |> File.read!() |> missing(file) end)
    |> Enum.sort_by(& &1["function"])
  end

  @doc """
  The public functions in `source` that lack a `@spec` or a `@doc`.

      iex> source = \"""
      ...> defmodule A do
      ...>   @moduledoc "A."
      ...>   @doc "F."
      ...>   @spec f(integer()) :: integer()
      ...>   def f(a), do: a
      ...>   def g(a), do: a
      ...>   @doc false
      ...>   def h, do: 1
      ...>   @impl true
      ...>   def init(a), do: a
      ...> end
      ...> \"""
      iex> Mix.Tasks.Health.Check.Specs.missing(source, "lib/a.ex")
      [%{"function" => "A.g/1", "file" => "lib/a.ex", "missing" => ["@spec", "@doc"]},
       %{"function" => "A.h/0", "file" => "lib/a.ex", "missing" => ["@spec"]}]
  """
  @spec missing(String.t(), Path.t()) :: [entry()]
  def missing(source, file) do
    source
    |> Code.string_to_quoted!()
    |> Params.modules(nil)
    |> Enum.flat_map(fn {mod, stmts} -> module_missing(mod, stmts, file) end)
  end

  @doc """
  The build errors for functions in `current` that lack a spec or a doc and
  are not on the base's list (`baseline`). A base from before this rule has
  no list: nothing to compare with.
  """
  @spec errors(map(), map()) :: [String.t()]
  def errors(%{"undocumented_functions" => allowed}, current) do
    allowed = MapSet.new(for fun <- allowed, attr <- fun["missing"], do: {fun["function"], attr})

    for fun <- current["undocumented_functions"],
        missing = Enum.reject(fun["missing"], &({fun["function"], &1} in allowed)),
        missing != [] do
      attrs = Enum.join(missing, " and ")

      "new public function without #{attrs}: #{fun["function"]} (#{fun["file"]}). " <>
        "Add #{attrs} (`@doc false` for an internal one; docs/coding-standards.md)."
    end
  end

  def errors(_baseline, _current), do: []

  defp module_missing(mod, stmts, file) do
    hidden = Enum.any?(stmts, &match?({:@, _, [{:moduledoc, _, [false]}]}, &1))
    specs = MapSet.new(Enum.flat_map(stmts, &spec_key/1))
    {funs, _state} = Enum.reduce(stmts, {[], %{doc: false, impl: false}}, &walk/2)

    for {{name, arity} = key, doc} <- funs |> Enum.reverse() |> Enum.uniq_by(&elem(&1, 0)),
        doc != :impl,
        missing = missing_attrs(MapSet.member?(specs, key), doc or hidden),
        missing != [] do
      %{"function" => "#{mod}.#{name}/#{arity}", "file" => file, "missing" => missing}
    end
  end

  defp missing_attrs(spec?, doc?),
    do: if(spec?, do: [], else: ["@spec"]) ++ if(doc?, do: [], else: ["@doc"])

  # Walks a module body in order: a @doc or @impl applies to the next def.
  defp walk({:@, _, [{:doc, _, _}]}, {acc, state}), do: {acc, %{state | doc: true}}
  defp walk({:@, _, [{:impl, _, _}]}, {acc, state}), do: {acc, %{state | impl: true}}

  defp walk({:def, _, [head | _]}, {acc, state}) do
    case {key(head), state} do
      {nil, _} -> {acc, %{doc: false, impl: false}}
      {key, %{impl: true}} -> {[{key, :impl} | acc], %{doc: false, impl: false}}
      {key, %{doc: doc}} -> {[{key, doc} | acc], %{doc: false, impl: false}}
    end
  end

  defp walk(_stmt, acc), do: acc

  defp key({:when, _, [call | _]}), do: key(call)
  defp key({name, _, args}) when is_atom(name), do: {name, length(List.wrap(args))}
  defp key(_head), do: nil

  defp spec_key({:@, _, [{:spec, _, [{:when, _, [spec | _]}]}]}),
    do: spec_key({:@, [], [{:spec, [], [spec]}]})

  defp spec_key({:@, _, [{:spec, _, [{:"::", _, [{name, _, args} | _]}]}]}) when is_atom(name),
    do: [{name, length(List.wrap(args))}]

  defp spec_key(_stmt), do: []
end
