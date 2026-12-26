defmodule TalesForge.Game.Chronicle.Talk.Read.Leave do
  @moduledoc """
  Free text whose own action leaves the current place becomes `/go out` before the Jev slot call (#1274). Pure.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Rules.Movement

  @replies Map.merge(
             Map.new(~w(ok yes yeah yep aye sure), &{&1, "/accept"}),
             Map.new(["no", "nah", "nope", "no thanks"], &{&1, "/decline"})
           )

  @spec answer([Facts.row()], String.t(), String.t()) :: Command.t() | nil
  def answer(rows, actor, text) do
    words =
      text
      |> String.downcase()
      |> String.replace(~r/[^\p{L}\s]/u, "")
      |> String.split()
      |> Enum.join(" ")

    with verb when is_binary(verb) <- Offers.open(rows, actor) && @replies[words] do
      %Command{verb: Command.verb(verb), actor: actor, input: text}
    end
  end

  @quoted ~r/"[^"]*"|\x{201C}[^\x{201D}]*\x{201D}/u
  @marks ~r/["\x{201C}\x{201D}]/u
  @clause_leave ~r/^(?:i'm leaving|im leaving|i leave)$/iu
  @door ~r/\b(?:towards|toward|to|for) the (?:\w+ )?door\b/iu

  @spec read([Facts.row()], String.t(), String.t()) ::
          Command.t() | {:clarify, map()} | nil
  def read(rows, actor, text) do
    action = own_action(text)

    if player?(rows, actor) and leaves?(action) and not names_other_place?(rows, actor, action) do
      go_out(rows, actor, text)
    end
  end

  defp player?(rows, actor),
    do: Enum.any?(Facts.facts(rows, "player"), &(&1["who"] == actor))

  defp own_action(text) do
    outside = Regex.replace(@quoted, text, " ")

    if outside != text and Regex.match?(~r/\p{L}/u, outside),
      do: outside,
      else: Regex.replace(@marks, text, " ")
  end

  defp leaves?(action) do
    plain = action |> String.replace(~r/[\x{2019}\x{2018}]/u, "'") |> String.downcase()

    Intent.way_out_text?(plain) or Regex.match?(@door, plain) or
      plain
      |> String.split(~r/[.!?;,]+|\b(?:and|then|but)\b/u)
      |> Enum.any?(&Regex.match?(@clause_leave, String.trim(&1)))
  end

  defp names_other_place?(rows, actor, action) do
    world = Facts.world(rows)
    here = Facts.place(rows, actor)

    words =
      " " <> (action |> String.downcase() |> String.replace(~r/[^\p{L}\p{N}']+/u, " ")) <> " "

    world
    |> Movement.places()
    |> Enum.reject(fn {id, _place} -> id == here end)
    |> Enum.any?(fn {id, place} ->
      Enum.any?(Movement.terms(id, place), &String.contains?(words, " " <> &1 <> " "))
    end)
  end

  defp go_out(rows, actor, text) do
    world = Facts.world(rows)
    from = Facts.place(rows, actor)
    routes = Movement.exits(world, from)

    if is_nil(Movement.way_out(world, from)) and length(routes) > 1 do
      {:clarify,
       %{
         verb: "go",
         argument: :place,
         problem: :missing,
         given: String.split(text),
         question: question(Enum.map(routes, &Movement.name(world, &1)))
       }}
    else
      case Commands.parse({rows, actor}, "/go out") do
        {:ok, command} -> %{command | input: text}
        other -> other
      end
    end
  end

  defp question(names) do
    {last, rest} = List.pop_at(names, -1)
    joined = if rest == [], do: last, else: Enum.join(rest, ", ") <> " or " <> last
    "Do you go to " <> joined <> "?"
  end
end
