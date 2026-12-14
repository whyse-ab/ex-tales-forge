defmodule TalesForge.Game.Ledger.Hooks.Request do
  @moduledoc """
  The command requests of the fact ledger (#899): `/`-commands and the NPC
  move `offer_lead <hook>`, whose player character is the session's player.
  `/look` and `/leads` only read.
  """

  alias TalesForge.Game.Ledger
  alias TalesForge.Game.Ledger.Commands
  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.Ledger.Hooks
  alias TalesForge.Game.Ledger.Hooks.Book
  alias TalesForge.Game.Ledger.Session

  @type row :: Ledger.row()
  @type who :: {String.t(), String.t()}

  @doc "Answers `input` from `actor` in `session_id`, as `Ledger.ask/3` replies."
  @spec run(Ecto.UUID.t(), [row()], who()) :: {term(), [row()]}
  def run(session_id, rows, {_actor, input} = who) do
    if String.starts_with?(input, ["/", "offer_lead "]),
      do: answer(rows, {session_id, who}, parse(input)) |> reply(session_id, rows),
      else: {{:error, "Only a slash command goes to the engine."}, rows}
  end

  defp reply({:reply, reply}, _session_id, rows), do: {reply, rows}

  defp reply({:book, who, result}, session_id, rows) do
    {reply, new} = Commands.booked(rows, who, result)
    {reply, Book.append(session_id, rows, new)}
  end

  @doc "The command of an input: `/leads`, `/ask`, `offer_lead` (#899), or a `Commands.parse/1` command."
  @spec parse(String.t()) :: {:ok, term()} | :error
  def parse(input) do
    case input |> String.downcase() |> String.split() do
      ["/leads"] -> {:ok, :leads}
      ["/ask" | rest] -> ask(rest)
      ["offer_lead", hook] -> {:ok, {:offer_lead, hook}}
      _other -> Commands.parse(input)
    end
  end

  defp answer(rows, {_session_id, {actor, _input}}, {:ok, :look}),
    do: {:reply, {:ok, Commands.look(rows, actor)}}

  defp answer(rows, {_session_id, {actor, _input}}, {:ok, :leads}),
    do: {:reply, {:ok, leads(rows, actor)}}

  defp answer(rows, {session_id, {actor, _input} = who}, {:ok, {:offer_lead, hook}}),
    do: {:book, who, offer(%{rows: rows, actor: actor}, {hook, Session.player(session_id)})}

  defp answer(rows, {_session_id, {actor, _input} = who}, {:ok, command}),
    do: {:book, who, Commands.check(rows, actor, command)}

  defp answer(_rows, {_session_id, who}, :error), do: {:book, who, {:refused, "unknown command"}}

  @doc "`/leads`: the hooks `actor` was offered, read from the `hook.offered` facts. Books nothing."
  @spec leads([row()], String.t()) :: String.t()
  def leads(rows, actor) do
    case Hooks.leads(rows, actor) do
      [] -> "You have no leads yet."
      leads -> "Your leads: " <> Enum.map_join(leads, " ", &"- #{&1.text}")
    end
  end

  @doc "Parses `/ask <person words> about <hook words>`."
  @spec ask([String.t()]) :: {:ok, {:ask, String.t(), String.t()}} | :error
  def ask(rest) do
    case Enum.split_while(rest, &(&1 != "about")) do
      {[_ | _] = person, ["about", _ | _] = about} ->
        {:ok, {:ask, Enum.join(person, " "), about |> tl() |> Enum.join(" ")}}

      _ ->
        :error
    end
  end

  @doc """
  Checks the NPC move `offer_lead <hook>`: `actor` offers a hook it knows to
  the player `character`. The engine books `hook.offered`.
  """
  @spec offer(%{rows: list(), actor: String.t()}, {String.t(), String.t() | nil}) :: term()
  def offer(%{rows: rows, actor: actor}, {hook, character}) do
    cond do
      hook not in Hooks.known(rows, actor) ->
        {:refused, "#{Facts.name(rows, actor)} does not know the lead #{hook}"}

      is_nil(character) ->
        {:refused, "there is no player character"}

      Hooks.offered?(rows, character, hook) ->
        {:refused, "#{Facts.name(rows, character)} was already offered the lead #{hook}"}

      true ->
        fact = %{
          "fact" => "hook.offered",
          "character" => character,
          "hook" => hook,
          "npc" => actor
        }

        {:ok, [fact], "#{Facts.name(rows, actor)} offers the lead #{hook}."}
    end
  end
end
