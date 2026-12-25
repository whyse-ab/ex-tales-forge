defmodule TalesForge.Game.CharacterVoice.MindStep.Interjection do
  @moduledoc """
  Witness interjection (#1257): when the player pushes the addressed
  character hard, one present witness steps in with one short line.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Session

  @spec put(map() | nil, map()) :: map() | nil
  def put(%{deltas: deltas, character_id: slug} = step, %{session: game} = turn) do
    if triggered?(deltas) do
      rows = turn.chronicle ++ turn.facts
      me = Session.id(game.id, slug) || slug
      place = Facts.place(rows, me)
      witnesses = deltas |> Map.get(:witnesses, []) |> Enum.flat_map(&witness(game.id, &1, place))
      Map.put(step, :interjection, decide(witnesses, turn.number))
    else
      step
    end
  end

  def put(step, _turn), do: step

  @spec triggered?(map()) :: boolean()
  def triggered?(deltas) do
    roll = Map.get(deltas, :roll)

    (is_number(deltas[:trust_delta]) and deltas.trust_delta <= -0.15) or
      (is_number(deltas[:pressure]) and deltas.pressure >= 2) or
      deltas[:strategy] in ["leave", "threaten_quietly"] or
      deltas[:mood] in ["cornered", "angry"] or
      (is_map(roll) and roll[:outcome] in ["success", "failure"])
  end

  @spec pick([map()], integer() | nil) :: map() | nil
  def pick(witnesses, turn) do
    witnesses
    |> Enum.reject(&cooldown?(&1, turn))
    |> Enum.sort_by(&{not &1.host?, -&1.extraversion, &1.slug})
    |> List.first()
  end

  defp decide([], _turn), do: nil

  defp decide(witnesses, turn) do
    case pick(witnesses, turn) do
      nil ->
        :cooldown

      w ->
        %{slug: w.slug, name: w.name, turn: turn}
    end
  end

  defp cooldown?(_witness, turn) when not is_integer(turn), do: false
  defp cooldown?(%{interjected_turn: last}, turn), do: last == turn - 1

  defp witness(game_id, slug, place) do
    case Characters.get(game_id, slug) do
      %{row: %{vitality: "dead"}} ->
        []

      %{personality: definition, runtime_state: runtime, row: row} ->
        ocean =
          definition["ocean"] || get_in(definition, ["motivations", "personality_traits"]) || %{}

        [
          %{
            slug: slug,
            name: definition["name"] || row.name || slug,
            host?: is_binary(place) and definition["default_location_id"] == place,
            extraversion: extraversion(ocean["extraversion"]),
            interjected_turn: runtime["interjected_turn"]
          }
        ]

      _none ->
        []
    end
  end

  defp extraversion(n) when is_number(n), do: n
  defp extraversion(_none), do: 0

  @spec tail(map()) :: String.t()
  def tail(step) do
    case section(%{mind_step: step}) do
      nil -> ""
      text -> "\n\n" <> text
    end
  end

  @spec section(map()) :: String.t() | nil
  def section(%{mind_step: %{interjection: %{name: name}}}) do
    "## Someone steps in\n" <>
      "#{name} is here and steps in: after your reply, #{name} says one short line in " <>
      "#{name}'s own voice, in character, about what #{name} sees. " <>
      "Keep it to one sentence from #{name}. #{name} does not hand " <>
      "over items or coins, or move anyone to another place."
  end

  def section(_context), do: nil

  @spec record(Ecto.Repo.t(), map(), map()) :: :ok
  def record(repo, game, %{ctx: %{mind_step: %{interjection: %{slug: slug, turn: turn}}}})
      when is_integer(turn) do
    case Characters.get(game.id, slug) do
      %{row: row} ->
        runtime = Map.put(row.runtime || %{}, "interjected_turn", turn)
        repo.update!(Ecto.Changeset.change(row, runtime: runtime))
        :ok

      _none ->
        :ok
    end
  end

  def record(_repo, _game, _store), do: :ok
end
