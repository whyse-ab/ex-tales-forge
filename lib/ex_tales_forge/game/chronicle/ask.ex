defmodule TalesForge.Game.Chronicle.Ask do
  @moduledoc """
  `/ask <npc> about <hook or name>` (#899). The player asks an NPC about a
  hook. The NPC's reply is a turn: the hook's text goes into that NPC's
  context for this one turn, and no fact is booked. When the NPC does not
  know the hook, or the person or the hook is not known, the engine books a
  `chronicle.refusal`, and the NPC turns the question down in character.

  The ask is the turn's raw action: the slash command, or the `/ask` command
  Jev read the free text as.
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Turn.State

  @typedoc "An ask for this turn: the NPC slug, and the hook text or the refusal reason."
  @type t :: %{npc: String.t() | nil, hook: String.t() | nil, refused: String.t() | nil}

  @doc "The `/ask` command of the turn, or nil."
  @spec command(State.t()) :: String.t() | nil
  def command(%State{raw_action: raw}), do: if(ask?(raw), do: raw)

  defp ask?(text) when is_binary(text),
    do: match?({:ok, {Commands.Ask, _args}}, Commands.parse(String.trim(text)))

  defp ask?(_text), do: false

  @doc """
  The ask of the turn, or nil. Books a refusal when the NPC does not know
  the hook.
  """
  @spec read(State.t()) :: t() | nil
  def read(%State{session: session} = turn) do
    with command when is_binary(command) <- command(turn),
         {:ok, {Commands.Ask, %{person: person, hook: word}}} <-
           Commands.parse(String.trim(command)),
         player when is_binary(player) <- Cast.player(session.id) do
      answer(%{id: session.id, player: player, command: command, person: person, word: word})
    else
      _no_ask -> nil
    end
  end

  defp answer(%{id: id, player: player, person: person, word: word} = ask) do
    rows = Chronicle.load(id)
    npc = person_id(id, rows, {player, person})
    hook = Hooks.resolve(rows, Enum.map(Hooks.hooks(rows), & &1.id), word)
    found = %{ask: ask, rows: rows, npc: npc, hook: hook, slug: npc && Session.slug(id, npc)}

    case refusal(found, person, word) do
      nil -> %{npc: found.slug, hook: hook.text, refused: nil}
      reason -> refuse(ask, reason, found.slug)
    end
  end

  defp refusal(%{npc: nil}, person, _word), do: "you see no #{person} here"
  defp refusal(%{hook: nil}, _person, word), do: "there is no lead #{word}"

  defp refusal(%{rows: rows, npc: npc, hook: hook}, _person, _word) do
    if hook.id in Hooks.known(rows, npc),
      do: nil,
      else: "#{Facts.name(rows, npc)} does not know the lead #{hook.id}"
  end

  defp refuse(%{id: id, player: player, command: command}, reason, slug) do
    Chronicle.run(id, {:refuse, player, command, reason})
    %{npc: slug, hook: nil, refused: reason}
  end

  # The perceived person `word` names: its slug, its name, or its first name.
  defp person_id(id, rows, {player, word}) do
    word = String.downcase(word)

    Enum.find(Facts.perceived(rows, player).people, fn npc ->
      name = String.downcase(Facts.name(rows, npc))
      word in [npc, Session.slug(id, npc), name, name |> String.split() |> hd()]
    end)
  end
end
