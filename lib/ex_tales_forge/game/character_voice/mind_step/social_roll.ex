defmodule TalesForge.Game.CharacterVoice.MindStep.SocialRoll do
  @moduledoc """
  The social roll of a turn for the mind step (#1244, decision 0116).

  It reads the roll that stage 3 already resolved (`turn.outcome.mechanical`)
  and never rolls again. Only a roll with a rolled d20 whose skill is one of
  `TalesForge.Game.Rules.TargetCheck.social_skills/0` counts.

  A live line such as "I intimidate Osric" is not a `/say` or a speak, so it
  has no addressed character. When such a turn rolled a social skill, the
  present character that the line names is the addressed character.
  """

  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Rules.TargetCheck
  alias TalesForge.Game.Turn.State

  @outcomes ~w(success partial_success failure)

  @doc "The move with the turn's social roll as `:roll`, or the move unchanged."
  @spec put(map(), State.t()) :: map()
  def put(move, %State{} = turn) do
    case roll(turn) do
      nil -> move
      roll -> Map.put(move, :roll, roll)
    end
  end

  @doc "The turn's social roll as `%{skill: skill, outcome: outcome}`, or nil."
  @spec roll(State.t()) :: %{skill: String.t(), outcome: String.t()} | nil
  def roll(%State{outcome: %{mechanical: mechanical}}) when is_map(mechanical) do
    skill = Map.get(mechanical, :skill)
    outcome = Map.get(mechanical, :outcome)

    if is_integer(Map.get(mechanical, :roll)) and skill in TargetCheck.social_skills() and
         outcome in @outcomes do
      %{skill: skill, outcome: outcome}
    end
  end

  def roll(_turn), do: nil

  @doc """
  The character that a turn with no listener addresses: the direct speak
  target when it is present at the place, else the present character that a
  social roll of the turn names, else nil.
  """
  @spec target(State.t(), map() | nil) :: String.t() | nil
  def target(%State{} = turn, outcome), do: speak_target(outcome) || target(turn)

  # The direct speak target when it is present at the place, else nil.
  defp speak_target(%{handler: %{handler: "speak", target: target}, board: %{world: world}})
       when is_binary(target) do
    if target in Map.get(world, "present_npcs", []), do: target
  end

  defp speak_target(_outcome), do: nil

  @doc """
  The present character that a turn with a social roll names, or nil when the
  turn has no social roll, names no present character, or names more than one.
  """
  @spec target(State.t()) :: String.t() | nil
  def target(%State{session: game} = turn) do
    if roll(turn), do: named_present(turn, game.id)
  end

  defp named_present(turn, game_id) do
    rows = State.rows(turn)
    player = Cast.player(game_id)
    words = words(turn.raw_action)
    handler_target = get_in(turn.outcome, [:handler, Access.key(:target)])

    present =
      rows
      |> Facts.perceived(player)
      |> Map.get(:people, [])
      |> Enum.map(&(Session.slug(game_id, &1) || &1))
      |> Enum.reject(&(&1 == player))

    named =
      Enum.filter(present, fn slug ->
        slug == handler_target or Enum.any?(names(turn.cast, slug), &(&1 in words))
      end)

    case Enum.uniq(named) do
      [slug] -> slug
      _none_or_many -> nil
    end
  end

  defp names(cast, slug) do
    name = get_in(cast, [slug, Access.key(:name)]) || ""

    [String.replace(slug, "_", " ") | String.split(name)]
    |> Enum.flat_map(&words/1)
    |> Enum.filter(&(String.length(&1) >= 4))
  end

  defp words(text) when is_binary(text),
    do: text |> String.downcase() |> String.split(~r/[^\p{L}\p{N}_]+/u, trim: true)

  defp words(_text), do: []
end
