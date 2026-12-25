defmodule TalesForge.Characters.Mind.Roll do
  @moduledoc """
  The social roll rules of one mind step (#1244, decision 0116). Pure.

  The move carries the turn's resolved social roll as
  `roll: %{skill: skill, outcome: outcome}`. Only `persuasion`, `deception`
  and `intimidation` with outcome `success`, `partial_success` or `failure`
  change the step. The rules run after the move-kind, pressure and ladder
  rules, and they never pick `confess`.
  """

  alias TalesForge.Characters.Charisma
  alias TalesForge.Characters.Mind.Ladder

  @skills ~w(persuasion deception intimidation)
  @outcomes ~w(success partial_success failure)
  @small_step 0.05

  @typedoc "The posture of this turn and the saved strategy before this turn."
  @type turn :: {map(), String.t() | nil}

  @typedoc "The social roll of one turn: its skill and its outcome."
  @type t :: %{skill: String.t(), outcome: String.t()}

  @doc "The social roll of the move, or nil when the move has none that counts."
  @spec of(map()) :: t() | nil
  def of(%{roll: %{skill: skill, outcome: outcome}})
      when skill in @skills and outcome in @outcomes,
      do: %{skill: skill, outcome: outcome}

  def of(_move), do: nil

  @doc """
  Applies the roll rules to the deltas of this turn. `previous` is the saved
  strategy before this turn. With no roll, the deltas get `roll: nil` and
  stay as they are.
  """
  @spec apply(map(), t() | nil, turn()) :: map()
  def apply(deltas, nil, _turn), do: Map.put(deltas, :roll, nil)

  def apply(deltas, roll, {posture, _previous} = turn) do
    deltas
    |> change(roll, turn)
    |> guard_secret(posture)
    |> Map.put(:roll, roll)
  end

  # Winning intimidation: the character blinks one rung up the ladder, and
  # the mood moves to tense, or to cornered when it is already tense.
  defp change(deltas, %{skill: "intimidation", outcome: "success"}, {posture, _previous}) do
    strategy = Ladder.step_up(posture, deltas.strategy, deltas.trust)

    deltas
    |> Map.put(:strategy, strategy)
    |> Map.put(:mood, intimidation_mood(deltas.mood))
    |> no_rise()
  end

  # Partial intimidation: the mood moves one step toward tense.
  defp change(deltas, %{skill: "intimidation", outcome: "partial_success"}, _turn) do
    deltas |> Map.put(:mood, toward_tense(deltas.mood)) |> no_rise()
  end

  # Winning persuasion: the stance softens, and trust rises by the small step.
  defp change(deltas, %{skill: "persuasion", outcome: "success"}, {posture, previous}) do
    deltas
    |> Map.put(:strategy, soft(posture, previous))
    |> trust_by(@small_step)
  end

  # Partial persuasion: the stance softens, and trust stays as it is.
  defp change(deltas, %{skill: "persuasion", outcome: "partial_success"}, {posture, previous}) do
    Map.put(deltas, :strategy, soft(posture, previous))
  end

  # Winning deception: a bluff that lands moves like pressure that is not
  # hard evidence: one rung up the ladder, and the mood moves toward tense.
  defp change(deltas, %{skill: "deception", outcome: "success"}, {posture, _previous}) do
    strategy = Ladder.step_up(posture, deltas.strategy, deltas.trust)

    deltas
    |> Map.put(:strategy, strategy)
    |> Map.put(:mood, intimidation_mood(deltas.mood))
    |> no_rise()
  end

  defp change(deltas, %{skill: "deception", outcome: "partial_success"}, _turn) do
    deltas |> Map.put(:mood, toward_tense(deltas.mood)) |> no_rise()
  end

  # A lost social roll, or a deception that is caught: the stance hardens,
  # and trust drops by a small extra step.
  defp change(deltas, %{outcome: "failure"}, {posture, _previous}) do
    strategy = harden(posture, deltas.strategy, deltas.trust)

    deltas
    |> Map.put(:strategy, strategy)
    |> trust_by(-@small_step)
  end

  # A posture that starts on `confess` keeps its strategy from the ladder rules.
  defp soft(%{strategy: "confess"}, _previous), do: "confess"

  defp soft(posture, previous) do
    if previous == "bargain" or posture.strategy == "bargain", do: "bargain", else: "test"
  end

  defp harden(%{strategy: "confess"}, strategy, _trust), do: strategy
  defp harden(posture, strategy, trust), do: Ladder.step_up(posture, strategy, trust)

  defp intimidation_mood(mood) when mood in ["calm", "warm", "guarded"], do: "tense"
  defp intimidation_mood("tense"), do: "cornered"
  defp intimidation_mood(mood), do: mood

  defp toward_tense(mood) when mood in ["calm", "warm"], do: "guarded"
  defp toward_tense("guarded"), do: "tense"
  defp toward_tense(mood), do: mood

  # Trust does not rise on a threat or a bluff: a positive change of this
  # turn goes back to the trust before the turn.
  defp no_rise(%{trust_delta: delta} = deltas) when delta > 0.0 do
    %{deltas | trust: deltas.trust_before, trust_delta: 0.0}
  end

  defp no_rise(deltas), do: deltas

  defp trust_by(deltas, step) do
    scaled = Charisma.scale_delta(step, Map.get(deltas, :player_cha))
    trust = clamp(deltas.trust + scaled)
    %{deltas | trust: trust, trust_delta: Float.round(trust - deltas.trust_before, 4)}
  end

  defp clamp(value), do: value |> max(-1.0) |> min(1.0) |> Float.round(4)

  # Secret guard: a roll never picks `confess` unless the posture starts on it.
  defp guard_secret(%{strategy: "confess"} = deltas, %{strategy: start})
       when start != "confess" do
    Map.put(deltas, :strategy, "stall")
  end

  defp guard_secret(deltas, _posture), do: deltas

  @doc "The short tail line of the roll, or nil."
  @spec line(t() | nil) :: String.t() | nil
  def line(%{skill: "intimidation", outcome: "success"}),
    do: "The speaker's intimidation worked: you flinch, but you do not give anything away."

  def line(%{skill: "intimidation", outcome: "partial_success"}),
    do: "The speaker's intimidation half worked: you tense, but you hold your ground."

  def line(%{skill: "intimidation", outcome: "failure"}),
    do: "The speaker's intimidation failed: you harden, and you trust them less."

  def line(%{skill: "persuasion", outcome: "success"}),
    do: "The speaker's persuasion worked: you soften, and you trust them a little more."

  def line(%{skill: "persuasion", outcome: "partial_success"}),
    do: "The speaker's persuasion half worked: you soften a little, but you stay careful."

  def line(%{skill: "persuasion", outcome: "failure"}),
    do: "The speaker's persuasion failed: you trust them less."

  def line(%{skill: "deception", outcome: "success"}),
    do: "The speaker's deception worked: you take the bait, but you do not give anything away."

  def line(%{skill: "deception", outcome: "partial_success"}),
    do: "The speaker's deception half worked: you tense, but you stay careful."

  def line(%{skill: "deception", outcome: "failure"}),
    do: "The speaker's deception failed: you see through it, and you trust them less."

  def line(_roll), do: nil
end
