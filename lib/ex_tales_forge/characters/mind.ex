defmodule TalesForge.Characters.Mind do
  @moduledoc """
  One pure mind step for every character (#1231, decision 0116).

  `step/2` takes the character's current state and this turn's structured move,
  updates bounded trust (`-1.0..1.0`), mood (from a small closed set) and active
  posture, and picks one strategy for `CharacterVoice` to play.

  In PR 1 the move comes only from structured Chronicle facts (addressed command,
  evidence items in the scene or shown by the player, witnesses at the place).
  State updates are idempotent per turn number: applying the same turn number
  twice changes nothing.
  """

  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.People
  alias TalesForge.Characters.Person
  alias TalesForge.Characters.Postures

  @strategies Postures.strategies()
  @moods ~w(calm warm guarded tense cornered angry resigned)

  @trust_min -1.0
  @trust_max 1.0

  @typedoc "Structured facts and move kind for one turn."
  @type move :: %{
          optional(:kind) => :polite | :helpful | :neutral | :pressure | :exposed | :hostile,
          optional(:command) => :say | :ask | nil,
          optional(:items) => [String.t()],
          optional(:shown_items) => [String.t()],
          optional(:witnesses) => [String.t()],
          optional(:turn_number) => integer() | nil
        }

  @typedoc "The active posture picked for this turn."
  @type posture :: %{
          id: String.t(),
          maslow: String.t() | nil,
          concerns: [map()],
          stance: String.t() | nil,
          strategy: String.t() | nil
        }

  @typedoc "The character's input state for `step/2`."
  @type state :: %{
          required(:definition) => map(),
          optional(:trust) => number(),
          optional(:mood) => String.t() | nil,
          optional(:runtime) => map(),
          optional(:turn_number) => integer() | nil
        }

  @typedoc "The state deltas returned by `step/2`."
  @type deltas :: %{
          changed?: boolean(),
          trust: float(),
          trust_delta: float(),
          mood: String.t(),
          posture: posture(),
          posture_id: String.t(),
          strategy: String.t(),
          turn_number: integer() | nil
        }

  @doc "The closed set of strategy names."
  @spec strategies() :: [String.t()]
  def strategies, do: @strategies

  @doc "The closed set of mood words written to `characters.mood`."
  @spec moods() :: [String.t()]
  def moods, do: @moods

  @doc """
  Static mind fields for the cached `You` sheet prefix: OCEAN traits, default
  Maslow level and concerns, plus backstory, secret, tells and when-pressed notes.
  """
  @spec static_fields(map()) :: map()
  def static_fields(definition) when is_map(definition) do
    %{
      "ocean" => ocean(definition),
      "maslow" => definition["maslow"],
      "concerns" => Enum.map(List.wrap(definition["concerns"]), & &1["text"])
    }
    |> put_text_fields(definition)
  end

  defp ocean(definition),
    do: definition["ocean"] || get_in(definition, ["motivations", "personality_traits"])

  defp put_text_fields(map, definition) do
    Enum.reduce(~w(backstory secret tells when_pressed), map, &put_text(&2, &1, definition[&1]))
  end

  defp put_text(map, key, value) when is_binary(value) and value != "",
    do: Map.put(map, key, value)

  defp put_text(map, _key, _value), do: map

  @doc """
  Pure mind step: updates trust, mood and posture and picks one strategy.
  Returns `{deltas, strategy}`. Idempotent when `runtime["mind_turn"]`
  already matches `turn_number`.
  """
  @spec step(state(), move()) :: {deltas(), String.t()}
  def step(%{definition: definition} = state, move) when is_map(definition) and is_map(move) do
    runtime = Map.get(state, :runtime) || %{}
    turn_number = Map.get(move, :turn_number, Map.get(state, :turn_number))
    trust = clamp(Map.get(state, :trust) || 0.0)

    if is_integer(turn_number) and runtime["mind_turn"] == turn_number do
      unchanged(state, %{runtime: runtime, trust: trust, turn_number: turn_number}, move)
    else
      advance(definition, %{trust: trust, turn_number: turn_number}, move)
    end
  end

  @doc "The first posture of `definition` that `facts` meets, else the default posture."
  @spec pick_posture(map(), map()) :: posture()
  def pick_posture(definition, facts) when is_map(definition) and is_map(facts) do
    Postures.validate!(definition, "character definition")

    definition
    |> Map.get("postures")
    |> List.wrap()
    |> Enum.find(&matches?(&1["when"] || %{}, facts))
    |> build_posture(definition)
  end

  @doc """
  Classifies a PR 1 move from structured facts (command, evidence items,
  witnesses) when no explicit `:kind` is given.
  """
  @spec classify_move(map(), move()) ::
          :polite | :helpful | :neutral | :pressure | :exposed | :hostile
  def classify_move(_definition, %{kind: kind})
      when kind in [:polite, :helpful, :neutral, :pressure, :exposed, :hostile],
      do: kind

  def classify_move(definition, move) when is_map(definition) and is_map(move) do
    postures = definition |> Map.get("postures") |> List.wrap()

    cond do
      evidence_present?(postures, move) and witness_present?(postures, move) -> :exposed
      evidence_present?(postures, move) -> :pressure
      move[:command] in [:say, :ask] -> :polite
      true -> :neutral
    end
  end

  @doc """
  Formats the dynamic mind tail placed right before the `This turn` section
  in `CharacterVoice`, keeping the static `You` prefix byte-identical.
  """
  @spec tail(deltas() | nil) :: String.t() | nil
  def tail(nil), do: nil

  def tail(%{posture: posture} = deltas) do
    lines =
      [
        "## Your mind right now",
        "Mood: #{deltas.mood}",
        "Trust toward speaker: #{format_trust(deltas.trust)}",
        "Posture: #{deltas.posture_id}",
        posture.maslow && "Maslow: #{posture.maslow}",
        posture.stance && "Stance: #{posture.stance}",
        concerns_line(posture.concerns),
        "Strategy: #{deltas.strategy}",
        "Play this strategy in your reply. Show your tells only in prose and body language; never mention numbers, labels or scores."
      ]
      |> Enum.reject(&is_nil/1)

    Enum.join(lines, "\n")
  end

  @doc """
  Reads the character's persisted state and computes `step/2` without writing
  anything to the database. Returns `nil` when the session has no such NPC.
  """
  @spec compute(Ecto.UUID.t(), String.t(), move()) :: {deltas(), String.t()} | nil
  def compute(session_id, npc_id, move) when is_binary(npc_id) and is_map(move) do
    case People.get(session_id, npc_id) do
      %Person{} = person ->
        trust = Relationships.score(person.row.id, Relationships.player_id(session_id))

        state = %{
          definition: person.personality,
          trust: trust,
          mood: person.runtime_state["mood"],
          runtime: person.runtime_state,
          turn_number: move[:turn_number]
        }

        step(state, move)

      nil ->
        nil
    end
  end

  @doc """
  Persists the deltas from `step/2` onto the character's relationship fact,
  `characters.mood` and `characters.runtime`. Idempotent per turn number.
  """
  @spec apply_deltas(Ecto.UUID.t(), String.t(), deltas()) :: :ok
  def apply_deltas(_session_id, _npc_id, %{changed?: false}), do: :ok

  def apply_deltas(session_id, npc_id, %{changed?: true} = deltas) when is_binary(npc_id) do
    case People.get(session_id, npc_id) do
      %Person{} = person ->
        if already_applied?(person.runtime_state, deltas.turn_number) do
          :ok
        else
          persist_person({session_id, npc_id}, person, deltas)
        end

      nil ->
        :ok
    end
  end

  defp already_applied?(runtime, turn_number) when is_integer(turn_number),
    do: runtime["mind_turn"] == turn_number

  defp already_applied?(_runtime, _turn_number), do: false

  defp persist_person({session_id, npc_id}, person, deltas) do
    {:ok, _score} = Relationships.put(session_id, npc_id, clamp(deltas.trust))

    runtime =
      person.runtime_state
      |> Map.put("mood", deltas.mood)
      |> Map.put("posture", deltas.posture_id)
      |> Map.put("strategy", deltas.strategy)
      |> maybe_put_turn(deltas.turn_number)

    _updated = People.update!(person, runtime)
    :ok
  end

  defp maybe_put_turn(runtime, turn_number) when is_integer(turn_number),
    do: Map.put(runtime, "mind_turn", turn_number)

  defp maybe_put_turn(runtime, _turn_number), do: runtime

  defp unchanged(state, %{runtime: runtime, trust: trust, turn_number: turn_number}, move) do
    posture = pick_posture(state.definition, Map.put(move, :trust, trust))
    strategy = valid_strategy(runtime["strategy"], posture, trust)
    mood = valid_mood(state[:mood] || runtime["mood"])

    deltas = %{
      changed?: false,
      trust: trust,
      trust_delta: 0.0,
      mood: mood,
      posture: posture,
      posture_id: runtime["posture"] || posture.id,
      strategy: strategy,
      turn_number: turn_number
    }

    {deltas, strategy}
  end

  defp advance(definition, %{trust: trust, turn_number: turn_number}, move) do
    kind = classify_move(definition, move)
    delta = trust_delta(kind)
    new_trust = clamp(trust + delta)
    posture = pick_posture(definition, Map.put(move, :trust, new_trust))
    strategy = pick_strategy(posture, new_trust, kind)
    mood = pick_mood(strategy, new_trust, kind)

    deltas = %{
      changed?: true,
      trust: new_trust,
      trust_delta: delta,
      mood: mood,
      posture: posture,
      posture_id: posture.id,
      strategy: strategy,
      turn_number: turn_number
    }

    {deltas, strategy}
  end

  defp trust_delta(:helpful), do: 0.05
  defp trust_delta(:polite), do: 0.05
  defp trust_delta(:neutral), do: 0.0
  defp trust_delta(:pressure), do: -0.15
  defp trust_delta(:exposed), do: -0.20
  defp trust_delta(:hostile), do: -0.25

  defp pick_strategy(%{strategy: strategy}, _trust, _kind) when strategy in @strategies,
    do: strategy

  defp pick_strategy(_posture, trust, :hostile) do
    cond do
      trust <= -0.6 -> "leave"
      trust <= -0.3 -> "threaten_quietly"
      true -> "deflect"
    end
  end

  defp pick_strategy(_posture, trust, :exposed) do
    cond do
      trust >= 0.6 -> "confess"
      trust <= -0.5 -> "leave"
      true -> "deflect"
    end
  end

  defp pick_strategy(_posture, trust, :pressure) do
    cond do
      trust >= 0.3 -> "bargain"
      trust <= -0.5 -> "threaten_quietly"
      trust <= 0.0 -> "deny"
      true -> "obfuscate"
    end
  end

  defp pick_strategy(_posture, trust, :neutral) do
    if trust < 0.0, do: "stall", else: "test"
  end

  defp pick_strategy(_posture, trust, kind) when kind in [:polite, :helpful] do
    cond do
      trust <= -0.4 -> "stall"
      trust >= 0.5 -> "bargain"
      true -> "test"
    end
  end

  defp pick_mood("confess", _trust, _kind), do: "resigned"
  defp pick_mood("leave", _trust, _kind), do: "angry"
  defp pick_mood("threaten_quietly", _trust, _kind), do: "angry"
  defp pick_mood(_strategy, trust, _kind) when trust <= -0.6, do: "angry"
  defp pick_mood(_strategy, trust, :exposed) when trust < 0.6, do: "cornered"

  defp pick_mood(strategy, _trust, kind)
       when strategy in ["deny", "deflect", "bargain"] and kind in [:pressure, :exposed, :hostile],
       do: "tense"

  defp pick_mood(strategy, trust, _kind)
       when strategy in ["obfuscate", "stall"] or trust < 0.0,
       do: "guarded"

  defp pick_mood(_strategy, trust, kind)
       when trust >= 0.3 and kind in [:polite, :helpful],
       do: "warm"

  defp pick_mood(_strategy, _trust, _kind), do: "calm"

  defp valid_strategy(strategy, _posture, _trust) when strategy in @strategies, do: strategy
  defp valid_strategy(_other, posture, trust), do: pick_strategy(posture, trust, :neutral)

  defp valid_mood(mood) when mood in @moods, do: mood
  defp valid_mood(_other), do: "calm"

  defp evidence_present?(postures, move) do
    Enum.any?(postures, fn posture ->
      conditions = posture["when"] || %{}
      has_item_cond?(conditions, move)
    end)
  end

  defp has_item_cond?(conditions, move) do
    has_any = conditions["has_any_item"]
    shown_any = conditions["shown_any_item"]

    (is_list(has_any) and holds?("has_any_item", has_any, move)) or
      (is_list(shown_any) and holds?("shown_any_item", shown_any, move))
  end

  defp witness_present?(postures, move) do
    Enum.any?(postures, fn posture ->
      case get_in(posture, ["when", "witnesses_present"]) do
        slugs when is_list(slugs) -> holds?("witnesses_present", slugs, move)
        _ -> false
      end
    end)
  end

  defp build_posture(nil, definition) do
    %{
      id: "default",
      maslow: definition["maslow"],
      concerns: List.wrap(definition["concerns"]),
      stance: nil,
      strategy: nil
    }
  end

  defp build_posture(found, _definition) do
    %{
      id: found["id"],
      maslow: found["maslow"],
      concerns: found["concerns"],
      stance: found["stance"],
      strategy: found["strategy"]
    }
  end

  defp matches?(conditions, facts) do
    Enum.all?(conditions, fn {key, value} -> holds?(key, value, facts) end)
  end

  defp holds?("has_any_item", ids, facts),
    do: any_in?(ids, List.wrap(facts[:items]) ++ List.wrap(facts[:shown_items]))

  defp holds?("shown_any_item", ids, facts), do: any_in?(ids, facts[:shown_items])
  defp holds?("witnesses_present", slugs, facts), do: any_in?(slugs, facts[:witnesses])
  defp holds?("witnesses_absent", slugs, facts), do: not any_in?(slugs, facts[:witnesses])
  defp holds?("min_trust", min, facts), do: (facts[:trust] || 0.0) >= min
  defp holds?("max_trust", max, facts), do: (facts[:trust] || 0.0) <= max

  defp any_in?(wanted, have), do: Enum.any?(wanted, &(&1 in List.wrap(have)))

  defp clamp(value) when is_number(value) do
    value
    |> max(@trust_min)
    |> min(@trust_max)
    |> Float.round(4)
  end

  defp format_trust(value), do: :erlang.float_to_binary(value * 1.0, decimals: 2)

  defp concerns_line([]), do: nil

  defp concerns_line(concerns) do
    texts =
      concerns
      |> Enum.map(& &1["text"])
      |> Enum.reject(&(&1 in [nil, ""]))

    case texts do
      [] -> nil
      list -> "Concerns: " <> Enum.join(list, "; ")
    end
  end
end
