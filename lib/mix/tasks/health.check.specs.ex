defmodule Mix.Tasks.Health.Check.Specs do
  @moduledoc """
  Finds public `lib/` functions without a `@spec`, and fails new ones
  that the base commit's list does not allow.
  """

  alias Mix.Tasks.Health.Check.Params
  alias TalesForge.Ops.Deploy

  @type entry :: %{String.t() => String.t() | [String.t()]}

  @doc false
  @spec collect(Path.t()) :: [entry()]
  def collect(dir \\ "lib") do
    lanes = Deploy.lanes()

    "#{dir}/**/*.ex"
    |> Path.wildcard()
    |> Enum.reject(&Deploy.admin_file?(lanes, &1))
    |> Enum.flat_map(fn file -> file |> File.read!() |> missing(file) end)
    |> Enum.sort_by(& &1["function"])
  end

  @doc ~S"""
  The public functions in `source` that lack a `@spec`.

      iex> source = \"""
      ...> defmodule A do
      ...>   @spec f(integer()) :: integer()
      ...>   def f(a), do: a
      ...>   def g(a), do: a
      ...>   @impl true
      ...>   def init(a), do: a
      ...> end
      ...> \"""
      iex> Mix.Tasks.Health.Check.Specs.missing(source, "lib/a.ex")
      [%{"function" => "A.g/1", "file" => "lib/a.ex", "missing" => ["@spec"]}]
  """
  @spec missing(String.t(), Path.t()) :: [entry()]
  def missing(source, file) do
    source
    |> Code.string_to_quoted!()
    |> Params.modules(nil)
    |> Enum.flat_map(fn {mod, stmts} -> module_missing(mod, stmts, file) end)
  end

  @doc false
  @spec errors(map(), map()) :: [String.t()]
  def errors(%{"undocumented_functions" => allowed}, current) do
    allowed = MapSet.new(for fun <- allowed, "@spec" in fun["missing"], do: fun["function"])

    for fun <- current["undocumented_functions"], fun["function"] not in allowed do
      "new public function without @spec: #{fun["function"]} (#{fun["file"]}). " <>
        "Add @spec (docs/coding-standards.md)."
    end
  end

  def errors(_baseline, _current), do: []

  defp module_missing(mod, stmts, file) do
    specs = MapSet.new(Enum.flat_map(stmts, &spec_key/1))
    {funs, _state} = Enum.reduce(stmts, {[], false}, &walk/2)

    for {{name, arity} = key, impl} <- funs |> Enum.reverse() |> Enum.uniq_by(&elem(&1, 0)),
        not impl,
        not MapSet.member?(specs, key) do
      %{"function" => "#{mod}.#{name}/#{arity}", "file" => file, "missing" => ["@spec"]}
    end
  end

  defp walk({:@, _, [{:impl, _, _}]}, {acc, _impl}), do: {acc, true}

  defp walk({:def, _, [head | _]}, {acc, impl}) do
    case key(head) do
      nil -> {acc, false}
      key -> {[{key, impl} | acc], false}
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
