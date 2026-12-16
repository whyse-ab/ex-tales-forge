defmodule TalesForge.Scenario do
  @moduledoc """
  Engine scenarios (#946, decision 0038): a world, an actor, a script of typed
  commands, and the replies and facts the engine gives. A scenario calls no Jev
  and no LLM. It looks only at what the chronicle replies and books, so it
  keeps working when the code under it changes.

  Write a scenario test when you add or change a slash command, or a rule that
  decides what the chronicle books (a refusal, a tick, a purse, a place).
  Free text that Jev reads and the narration are other test layers.

  Each step plays through `TalesForge.Game.Chronicle.run/2` with
  the `Command` that the slash parser builds from its typed input
  (`ChronicleTyped`). An NPC line `offer_lead <hook>` (an NPC move, not
  a slash command) plays as `{:offer_lead, npc, player, hook}`, offered to the
  actor of the scenario.

  A slug names a person (`"innkeep"`); the helper finds its chronicle id. On a
  seeded world the ids are the slugs.
  """

  import ExUnit.Assertions

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Sessions

  defstruct [:session, :actor, steps: []]

  @type t :: %__MODULE__{session: Ecto.UUID.t(), actor: String.t() | nil, steps: [map()]}

  @doc """
  Starts the world and returns a scenario. `world` is `:tin_valley` (a new
  session with the real pack facts) or a list of seed facts. `as:` is the
  slug of the actor (default: the player character).
  """
  @spec new(:tin_valley | [map()], keyword()) :: t()
  def new(world, opts \\ [])

  def new(:tin_valley, opts) do
    {:ok, session} = Sessions.create_session(%{name: "Scenario", adventure_id: "tin_valley"})
    _ = Chronicle.run(session.id, :start)
    scenario(session.id, opts)
  end

  def new(facts, opts) when is_list(facts) do
    {:ok, session} = Sessions.create_session(%{name: "Scenario"})
    TalesForge.DataCase.clear_chronicle!(session.id)
    _ = Chronicle.run(session.id, {:seed, facts})
    scenario(session.id, opts)
  end

  defp scenario(session_id, opts) do
    scenario = %__MODULE__{session: session_id}
    actor = if slug = opts[:as], do: id(scenario, slug), else: Cast.player(session_id)
    %{scenario | actor: actor}
  end

  @doc """
  Plays the commands in order. A command is a string the actor types, or
  `{slug, command}` for another character.
  """
  @spec play(t(), [String.t() | {String.t(), String.t()}]) :: t()
  def play(scenario, commands), do: Enum.reduce(commands, scenario, &step(&2, &1))

  defp step(scenario, {slug, input}), do: step(scenario, id(scenario, slug), input)
  defp step(scenario, input), do: step(scenario, scenario.actor, input)

  defp step(scenario, actor, input) do
    before = rows(scenario)

    outcome =
      case request(scenario, actor, input) do
        {:reply, reply} -> reply
        request -> Chronicle.run(scenario.session, request)
      end

    after_rows = rows(scenario)

    step = %{
      input: input,
      actor: actor,
      outcome: outcome,
      booked: Enum.drop(after_rows, length(before)),
      tick_before: Facts.tick(before),
      tick: Facts.tick(after_rows)
    }

    %{scenario | steps: scenario.steps ++ [step]}
  end

  defp request(scenario, npc, "offer_lead " <> hook),
    do: {:offer_lead, npc, scenario.actor, String.trim(hook)}

  defp request(scenario, actor, input) do
    case ChronicleTyped.request(rows(scenario), actor, input) do
      {:play, %Chronicle.Command{} = command} -> {:command, command}
      {:play, refuse} -> refuse
      {:reply, reply} -> {:reply, reply}
    end
  end

  @doc "Adds the facts `facts` to the world (at tick 0, as the engine seeds)."
  @spec seed(t(), [map()]) :: t()
  def seed(scenario, facts) do
    _ = Chronicle.run(scenario.session, {:seed, facts})
    scenario
  end

  @doc "The chronicle rows of the scenario, oldest first."
  @spec rows(t()) :: [Chronicle.row()]
  def rows(scenario), do: Chronicle.load(scenario.session)

  @doc "The steps played so far, oldest first."
  @spec steps(t()) :: [map()]
  def steps(scenario), do: scenario.steps

  @doc "The last step played, or nil."
  @spec last(t()) :: map() | nil
  def last(%{steps: steps}), do: List.last(steps)

  @doc "The chronicle id of the person `slug`. On a seeded world the slug is the id."
  @spec id(t(), String.t()) :: String.t()
  def id(scenario, slug), do: Session.id(scenario.session, slug) || slug

  @doc "The place of the person `who` (a slug, or `:actor`)."
  @spec place(t(), String.t() | :actor) :: String.t() | nil
  def place(scenario, who), do: Facts.place(rows(scenario), who(scenario, who))

  @doc "The session's world state (the stored place and the world clock)."
  @spec world(t()) :: map()
  def world(scenario), do: Sessions.get_session!(scenario.session).world_state

  @doc "The last step replied `{:ok, reply}`, and the reply contains `text`."
  def assert_reply(scenario, text) do
    ok =
      case outcome(scenario) do
        {:ok, reply} when is_binary(reply) -> String.contains?(reply, text)
        _other -> false
      end

    check(scenario, ok, "reply with #{inspect(text)}")
  end

  @doc """
  The last step was refused for `reason`: it booked one refusal with that
  reason and used no tick.
  """
  def assert_refused(scenario, reason) do
    step = last(scenario)

    check(
      scenario,
      match?({:refused, _}, step.outcome) and
        match?([%{kind: "chronicle.refusal", payload: %{"reason" => ^reason}}], step.booked) and
        step.tick == step.tick_before,
      "one refusal #{inspect(reason)} and no tick used"
    )
  end

  @doc """
  The last step replied `{:clarify, reason}`, with every key of the map
  `pattern` in `reason`, and booked nothing.
  """
  def assert_clarify(scenario, pattern) do
    step = last(scenario)

    check(
      scenario,
      match?({:clarify, reason} when is_map(reason), step.outcome) and
        subset?(pattern, elem(step.outcome, 1)) and step.booked == [] and
        step.tick == step.tick_before,
      "clarify #{inspect(pattern)}, nothing booked"
    )
  end

  @doc """
  The last step booked one fact for each pattern. A pattern is a map; each of
  its keys must be in the fact payload with the same value.
  """
  def assert_booked(scenario, patterns) do
    payloads = Enum.map(last(scenario).booked, & &1.payload)
    ok = Enum.all?(patterns, fn p -> Enum.count(payloads, &subset?(p, &1)) == 1 end)
    check(scenario, ok, "one booked fact for each of #{inspect(patterns)}")
  end

  @doc "The last step booked no row."
  def assert_no_booking(scenario),
    do: check(scenario, last(scenario).booked == [], "no booked row")

  @doc "The chronicle tick is `n`."
  def assert_tick(scenario, n),
    do: check(scenario, Facts.tick(rows(scenario)) == n, "tick #{n}")

  @doc "The stock of the seller `who`, in its stock container (#990), holds `items`."
  def assert_stock(scenario, who, items) do
    stock = for s <- Facts.stock(rows(scenario), who(scenario, who)), do: {s.id, s.quantity}

    check(
      scenario,
      Enum.all?(items, &(&1 in stock)),
      "#{who} has #{inspect(items)} in stock, has #{inspect(stock)}"
    )
  end

  @doc "The person `who` (a slug, or `:actor`) carries `items`, a list of `{item_id, quantity}`."
  def assert_holds(scenario, who, items) do
    held = for s <- Facts.inventory(rows(scenario), who(scenario, who)), do: {s.id, s.quantity}

    check(
      scenario,
      Enum.all?(items, &(&1 in held)),
      "#{who} holds #{inspect(items)}, has #{inspect(held)}"
    )
  end

  @doc "The purse of `who` (a slug, or `:actor`) holds `copper`."
  def assert_purse(scenario, who, copper) do
    purse = Facts.purse(rows(scenario), who(scenario, who))
    check(scenario, purse == copper, "#{who} has #{copper} copper, has #{purse}")
  end

  defp who(scenario, :actor), do: scenario.actor
  defp who(scenario, slug), do: id(scenario, slug)

  defp outcome(scenario), do: last(scenario).outcome

  defp subset?(pattern, map), do: Enum.all?(pattern, fn {k, v} -> Map.get(map, k) == v end)

  defp check(_scenario, true, _expected), do: true

  defp check(scenario, false, expected) do
    flunk("""
    Expected: #{expected}
    #{describe(last(scenario))}
    """)
  end

  defp describe(nil), do: "No step played."

  defp describe(step) do
    booked =
      Enum.map_join(step.booked, "\n", &"  #{&1.kind} tick #{&1.tick} #{inspect(&1.payload)}")

    """
    Step: #{inspect(step.input)} by #{step.actor}
    Outcome: #{inspect(step.outcome)}
    Tick: #{step.tick_before} -> #{step.tick}
    Booked:
    #{if booked == "", do: "  (nothing)", else: booked}\
    """
  end
end
