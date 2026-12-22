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

  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Turn.State

  @typedoc "An ask for this turn: the NPC slug, and the hook text or the refusal reason."
  @type t :: %{npc: String.t() | nil, hook: String.t() | nil, refused: String.t() | nil}

  @doc """
  The ask of the turn, or nil, and the turn. When the NPC does not know the
  hook, books a refusal on the turn (`TalesForge.Game.Turn.State.book/2`):
  the persist step writes it with the turn row (#930, #1093).
  """
  @spec read(State.t()) :: {t() | nil, State.t()}
  def read(%State{session: %{id: id}, raw_action: command, opts: opts} = turn)
      when is_binary(command) do
    with {:ok, parsed} <- parse_ask(opts[:ask], command),
         player when is_binary(player) <- Cast.player(id) do
      answer(turn, Map.merge(parsed, %{id: id, player: player, command: command}))
    else
      _no_ask -> {nil, turn}
    end
  end

  def read(turn), do: {nil, turn}

  defp parse_ask(%{"person" => person, "hook" => hook}, _command)
       when is_binary(person) and is_binary(hook),
       do: {:ok, %{person: person, hook: hook}}

  defp parse_ask(_ask, command), do: Commands.Ask.parse(String.split(command))

  defp answer(turn, %{id: id, player: player, hook: word} = ask) do
    rows = State.rows(turn)
    npc = person_id(rows, ask)
    hook = Hooks.resolve(rows, Enum.map(Hooks.hooks(rows), & &1.id), word)
    slug = npc && Session.slug(id, npc)

    case refusal(%{rows: rows, npc: npc, hook: hook}, ask) do
      nil ->
        {%{npc: slug, hook: hook.text, refused: nil}, turn}

      reason ->
        {_reply, turn} = State.book(turn, {:refuse, player, ask.command, reason})
        {%{npc: slug, hook: nil, refused: reason}, turn}
    end
  end

  defp refusal(%{npc: nil}, ask), do: "you see no #{ask.person} here"
  defp refusal(%{hook: nil}, ask), do: "there is no lead #{ask.hook}"

  defp refusal(%{rows: rows, npc: npc, hook: hook}, _ask) do
    if hook.id in Hooks.known(rows, npc),
      do: nil,
      else: "#{Facts.name(rows, npc)} does not know the lead #{hook.id}"
  end

  # The perceived person the ask names: its slug, name, first name, or shown label.
  defp person_id(rows, %{id: id, player: player, person: word}) do
    word = String.downcase(word)

    Enum.find(Facts.perceived(rows, player).people, fn npc ->
      name = String.downcase(Facts.name(rows, npc))
      shown = String.downcase(Names.shown(rows, player, npc))
      word in [npc, Session.slug(id, npc), name, name |> String.split() |> hd(), shown]
    end)
  end
end
