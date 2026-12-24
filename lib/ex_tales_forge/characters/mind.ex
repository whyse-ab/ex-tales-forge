defmodule TalesForge.Characters.Mind do
  @moduledoc """
  One pure mind step for every character (#1231, #1235, decision 0116).

  `step/2` takes the character's current state and this turn's move, updates
  bounded trust (`-1.0..1.0`), mood (from a small closed set) and active
  posture, and picks one strategy for `CharacterVoice` to play.

  The move comes from structured Chronicle facts (addressed command, evidence
  items in the scene or shown by the player, witnesses at the place) and from
  an optional gut-reaction tag (`:gut`) that the game reads. The structured
  facts are the floor: a softer tag never lowers a pressure, exposed or
  hostile move that the facts give.

  The posture's `strategy` is the starting strategy of that posture. Repeated
  pressure raises a pressure count (`runtime["mind_pressure"]`) and steps the
  strategy up the posture's ladder, one rung at a time.

  State updates are idempotent per turn number: applying the same turn number
  twice changes nothing.

  This module is pure: reading and writing persisted state lives at the edge in
  `TalesForge.Characters.Mind.Store` (exposed through `TalesForge.Characters`).
  """

  alias TalesForge.Characters.Mind.Moves
  alias TalesForge.Characters.Mind.Observation
  alias TalesForge.Characters.Mind.Strategy
  alias TalesForge.Characters.Mind.Trace
  alias TalesForge.Characters.Postures

  @strategies Postures.strategies()
  @moods ~w(calm warm guarded tense cornered angry resigned)

  @trust_min -1.0
  @trust_max 1.0

  @typedoc "Structured facts, move kind and gut-reaction tag for one turn."
  @type move :: %{
          optional(:kind) => :polite | :helpful | :neutral | :pressure | :exposed | :hostile,
          optional(:gut) => String.t() | nil,
          optional(:gut_reason) => String.t() | nil,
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
          trust_before: float(),
          trust: float(),
          trust_delta: float(),
          mood_before: String.t(),
          mood: String.t(),
          posture_before: String.t(),
          posture: posture(),
          posture_id: String.t(),
          strategy: String.t(),
          pressure: non_neg_integer(),
          move_kind: Moves.kind(),
          facts_floor?: boolean(),
          witnesses: [String.t()],
          posture_witness?: boolean(),
          evidence?: boolean(),
          turn_number: integer() | nil
        }

  @doc "The closed set of strategy names."
  @spec strategies() :: [String.t()]
  def strategies, do: @strategies

  @doc "The closed set of mood words written to `characters.mood`."
  @spec moods() :: [String.t()]
  def moods, do: @moods

  @doc "The closed set of gut-reaction tags."
  @spec tags() :: [String.t()]
  defdelegate tags, to: Moves

  @doc "Clamps a trust value to `-1.0..1.0`."
  @spec clamp_trust(number()) :: float()
  def clamp_trust(value) when is_number(value) do
    (value * 1.0)
    |> max(@trust_min)
    |> min(@trust_max)
    |> Float.round(4)
  end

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
  Pure mind step: updates trust, mood, posture and pressure count and picks
  one strategy. Returns `{deltas, strategy}`. Idempotent when
  `runtime["mind_turn"]` already matches `turn_number`.
  """
  @spec step(state(), move()) :: {deltas(), String.t()}
  def step(%{definition: definition} = state, move) when is_map(definition) and is_map(move) do
    runtime = Map.get(state, :runtime) || %{}
    turn_number = Map.get(move, :turn_number, Map.get(state, :turn_number))
    trust = clamp_trust(Map.get(state, :trust) || 0.0)

    before = %{
      runtime: runtime,
      trust: trust,
      mood: valid_mood(state[:mood] || runtime["mood"]),
      posture_id: runtime["posture"] || "default",
      turn_number: turn_number
    }

    if is_integer(turn_number) and runtime["mind_turn"] == turn_number do
      unchanged(definition, before, move)
    else
      advance(definition, before, move)
    end
  end

  @doc "The first posture of `definition` that `facts` meets, else the default posture."
  @spec pick_posture(map(), map()) :: posture()
  def pick_posture(definition, facts) when is_map(definition) and is_map(facts) do
    Postures.validate!(definition, "character definition")

    definition
    |> Map.get("postures")
    |> List.wrap()
    |> Enum.find(&Moves.matches?(&1["when"] || %{}, facts))
    |> build_posture(definition)
  end

  @doc """
  The move kind of this turn: an explicit `:kind`, else the structured-facts
  kind raised by the gut-reaction tag (`:gut`) when the tag is stronger.
  """
  @spec classify_move(map(), move()) ::
          :polite | :helpful | :neutral | :pressure | :exposed | :hostile
  defdelegate classify_move(definition, move), to: Moves, as: :classify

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
        "Play this strategy in your reply. Show your tells only in prose and body language; never mention numbers, labels or scores.",
        "Do not repeat the physical tell from your last reply, shown in the talk above; use another cue from ## Tells, or plain stillness when it fits better."
      ]
      |> Enum.reject(&is_nil/1)

    Enum.join(lines, "\n")
  end

  @doc """
  One plain-English observation for the player's dossier when trust shifts
  sharply in one turn, or `nil` for small or neutral steps.
  """
  @spec observation(deltas(), String.t()) :: String.t() | nil
  defdelegate observation(deltas, name), to: Observation, as: :for_deltas

  defp unchanged(definition, before, move) do
    %{runtime: runtime, trust: trust, mood: mood, turn_number: turn_number} = before
    classified = Moves.classify_with_floor(definition, move)
    posture = pick_posture(definition, Map.put(move, :trust, trust))
    strategy = Strategy.saved(runtime["strategy"], posture, trust)
    posture_id = runtime["posture"] || posture.id

    deltas =
      %{
        changed?: false,
        trust: trust,
        trust_delta: 0.0,
        mood: mood,
        posture: posture,
        posture_id: posture_id,
        strategy: strategy,
        pressure: Strategy.pressure_of(runtime),
        turn_number: turn_number
      }
      |> Trace.enrich({definition, move}, {%{before | posture_id: posture_id}, classified})

    {deltas, strategy}
  end

  defp advance(definition, before, move) do
    %{runtime: runtime, trust: trust, turn_number: turn_number} = before
    {kind, _floor?} = classified = Moves.classify_with_floor(definition, move)
    delta = trust_delta(kind)
    new_trust = clamp_trust(trust + delta)
    posture = pick_posture(definition, Map.put(move, :trust, new_trust))
    pressure = Strategy.next_pressure(Strategy.pressure_of(runtime), kind)
    strategy = Strategy.pick(posture, runtime["strategy"], {pressure, new_trust, kind})

    deltas =
      %{
        changed?: true,
        trust: new_trust,
        trust_delta: delta,
        mood: pick_mood(strategy, new_trust, kind),
        posture: posture,
        posture_id: posture.id,
        strategy: strategy,
        pressure: pressure,
        turn_number: turn_number
      }
      |> Trace.enrich({definition, move}, {before, classified})

    {deltas, strategy}
  end

  defp trust_delta(:helpful), do: 0.05
  defp trust_delta(:polite), do: 0.05
  defp trust_delta(:neutral), do: 0.0
  defp trust_delta(:pressure), do: -0.15
  defp trust_delta(:exposed), do: -0.20
  defp trust_delta(:hostile), do: -0.25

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

  defp valid_mood(mood) when mood in @moods, do: mood
  defp valid_mood(_other), do: "calm"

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
