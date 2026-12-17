defmodule TalesForge.Game.NpcActor do
  @moduledoc """
  The NPC Actor call (decision 0068). On a `/say` or `/ask` turn with one
  NPC as the listener, that NPC answers through its own call, in place of
  the GM call. The prompt has only this NPC's mind
  (`TalesForge.Characters.actor_sheet/3`), the room as this NPC sees it,
  the recent talk between the character and this NPC, and the words or the
  lead of this turn. It has no sheet, stock, hooks, secrets or memories of
  another person.
  """

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Context
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Turn.State
  alias TalesForge.Repo

  # The saved turns that the recent talk reads, and the most it shows.
  @scan 12
  @talk 3

  @doc """
  The NPC that answers the turn through the NPC Actor call, or nil: the
  listener of an addressed `/say`, or the NPC of an `/ask` that the engine
  did not refuse. `ask` is the turn's `Chronicle.Ask` or `Chronicle.Say`.
  """
  @spec npc(map() | nil) :: String.t() | nil
  def npc(%{npc: npc} = ask) when is_binary(npc), do: if(ask[:refused], do: nil, else: npc)
  def npc(_ask), do: nil

  @doc """
  The NPC Actor messages for the NPC `npc` (its slug): the system template,
  then one user message. `context` is the turn's GM context
  (`TalesForge.Game.Prompt.build/1`).
  """
  @spec messages(State.t(), map(), String.t()) :: [%{role: String.t(), content: String.t()}]
  def messages(%State{session: session} = turn, context, npc) do
    rows = State.rows(turn)
    me = Session.id(session.id, npc) || npc
    player = Cast.player(session.id)

    user =
      [
        sheet(context, npc, Facts.inventory(rows, me)),
        room(rows, me),
        talk(session.id, rows, {me, npc, player}),
        Context.player_request_section(context),
        this_turn(context.npc_hooks.ask, Names.shown(rows, me, player))
      ]
      |> Enum.reject(&(&1 in [nil, ""]))
      |> Enum.map_join("\n\n", &String.trim/1)

    [%{role: "system", content: system()}, %{role: "user", content: user}]
  end

  # The template, read at runtime: a release has priv in another place.
  defp system,
    do: File.read!(Path.join(:code.priv_dir(:ex_tales_forge), "prompts/npc_actor_system.txt"))

  defp sheet(context, npc, inventory) do
    Characters.actor_sheet(context.session_id, npc,
      character: get_in(context, [:world_state, "character", "name"]),
      stock: Map.get(context.intent_context, "npc_stock", %{}),
      hooks: context.npc_hooks,
      inventory: inventory
    )
  end

  # `/look` from the NPC's place: the room, the people and the things, as
  # this NPC sees them.
  defp room(rows, me) do
    {:ok, [], text} = Commands.Look.run(rows, me, [])
    "## The room as you see it\n" <> text
  end

  # The last saved turns in which the character spoke to this NPC: a `/say`
  # with words of a `said` fact to the NPC, or an `/ask` that names the NPC.
  defp talk(session_id, rows, {me, npc, player}) do
    said =
      for %{"speaker" => ^player, "listener" => ^me, "words" => words} <-
            Facts.facts(rows, "said"),
          do: words

    names = names(rows, me, npc)

    Turn
    |> where([t], t.game_session_id == ^session_id)
    |> order_by([t], desc: t.turn_number)
    |> limit(@scan)
    |> Repo.all()
    |> Enum.filter(&(said_to?(&1.player_action, said) or asked?(&1.player_action, names)))
    |> Enum.take(@talk)
    |> Enum.reverse()
    |> talk_section()
  end

  defp names(rows, me, npc) do
    name = Facts.word(rows, me)
    [npc, name, name |> String.split() |> List.first()]
  end

  defp said_to?("'" <> _rest = action, said), do: Enum.any?(said, &String.contains?(action, &1))

  defp said_to?("/say " <> _rest = action, said),
    do: Enum.any?(said, &String.contains?(action, &1))

  defp said_to?(_action, _said), do: false

  defp asked?(action, names) do
    case Commands.Ask.parse(String.split(action || "")) do
      {:ok, %{person: person}} -> String.downcase(person) in names
      _no_ask -> false
    end
  end

  defp talk_section([]), do: nil

  defp talk_section(turns) do
    lines =
      Enum.map_join(turns, "\n", fn turn ->
        "- The character: #{turn.player_action}\n  What happened: #{turn.narrative}"
      end)

    "## Your recent talk with the character (already done)\n" <> lines
  end

  # What the character says or asks this turn. `who` is the character as
  # this NPC sees them.
  defp this_turn(%{words: words} = said, who) do
    "## This turn\n#{upper_first(who)} says to you: <<player_text>>#{words}<</player_text>>#{said[:trade][:heard]}"
  end

  defp this_turn(%{hook: hook}, who) when is_binary(hook),
    do: "## This turn\n#{upper_first(who)} asks you about this lead: #{hook}"

  defp upper_first(<<first::utf8, rest::binary>>), do: String.upcase(<<first::utf8>>) <> rest
end
