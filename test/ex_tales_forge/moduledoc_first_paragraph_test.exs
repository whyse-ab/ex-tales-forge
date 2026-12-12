defmodule TalesForge.ModuledocFirstParagraphTest do
  @moduledoc """
  No `@moduledoc` links a public function of its own module in its first
  paragraph.

  ExDoc copies that paragraph to the API reference page. A short reference
  such as `` `trip/0` `` becomes a link there, it points at the reference page
  instead of the module, and `mix docs.check_links doc` fails in CI. Six
  commits fixed this by hand (993de6a, b5e0ccf, 1ffe1dd, ea39a29, 553424c,
  cfcc3b0). A full reference such as `` `TalesForge.AI.LLM.call/2` `` resolves,
  and a private or `@doc false` function gets no link, so both are fine.
  """
  use ExUnit.Case, async: true

  @local_ref ~r/`([a-z_][a-zA-Z0-9_]*[?!]?)\/(\d+)`/

  test "moduledoc first paragraphs do not link a function of the same module" do
    found =
      for module <- Application.spec(:ex_tales_forge, :modules),
          ref <- linked_local_refs(module),
          do: "#{inspect(module)} `#{ref}`"

    assert found == [], """
    These moduledocs link a function of their own module in the first paragraph:

    #{Enum.join(found, "\n")}

    ExDoc copies the first paragraph to the API reference page, where the link
    breaks (mix docs.check_links doc). Move the link below the first paragraph,
    or name the function in words.
    """
  end

  defp linked_local_refs(module) do
    case Code.fetch_docs(module) do
      {:docs_v1, _, :elixir, _, %{"en" => moduledoc}, _, entries} ->
        documented =
          for {{:function, name, arity}, _, _, doc, _} <- entries,
              doc != :hidden,
              into: MapSet.new(),
              do: "#{name}/#{arity}"

        for [name, arity] <-
              Regex.scan(@local_ref, first_paragraph(moduledoc), capture: :all_but_first),
            ref = "#{name}/#{arity}",
            MapSet.member?(documented, ref),
            do: ref

      _ ->
        []
    end
  end

  defp first_paragraph(text), do: text |> String.split(~r/\n\s*\n/, parts: 2) |> hd()
end
