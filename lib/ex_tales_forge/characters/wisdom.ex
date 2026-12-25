defmodule TalesForge.Characters.Wisdom do
  @moduledoc """
  Wisdom (WIS) bands and the free perception tells that a player reads from
  the psyche and mind state of the characters in the current place.
  """

  @type band :: :low | :average | :high

  import Ecto.Query

  alias TalesForge.Characters.Charisma
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Repo

  @strong_moods ~w(angry tense cornered)
  @calm_moods ~w(calm warm cheerful)
  @guarded_strategies ~w(deny deflect obfuscate stall)
  @low_trust -0.2

  @doc """
      iex> TalesForge.Characters.Wisdom.band(8)
      :low
      iex> TalesForge.Characters.Wisdom.band(9)
      :average
      iex> TalesForge.Characters.Wisdom.band(13)
      :average
      iex> TalesForge.Characters.Wisdom.band(14)
      :high
      iex> TalesForge.Characters.Wisdom.band(nil)
      :average
  """
  @spec band(term()) :: band()
  def band(wis) when is_integer(wis) and wis <= 8, do: :low
  def band(wis) when is_integer(wis) and wis >= 14, do: :high
  def band(_wis), do: :average

  @spec states(Ecto.UUID.t() | nil, [String.t()]) :: [map()]
  def states(game_id, slugs) when is_binary(game_id) and is_list(slugs) do
    player_id = Relationships.player_id(game_id)

    GameCharacter
    |> where([c], c.game_session_id == ^game_id and c.slug in ^slugs and c.controller == "gm")
    |> order_by([c], asc: c.slug)
    |> Repo.all()
    |> Enum.reject(&(&1.vitality == "dead"))
    |> Enum.map(&state(&1, player_id))
  end

  def states(_game_id, _slugs), do: []

  defp state(row, player_id) do
    runtime = row.runtime || %{}

    %{}
    |> Map.put(:slug, row.slug)
    |> Map.put(:name, row.name || row.slug)
    |> Map.put(:mood, row.mood)
    |> Map.put(:strategy, runtime["strategy"])
    |> Map.put(:trust, Relationships.score(row.id, player_id))
  end

  @spec gm_section(map()) :: String.t() | nil
  def gm_section(context) when is_map(context) do
    case get_in(context, [:world_state, "character", "stats", "CHA"]) do
      cha when is_integer(cha) ->
        join("## First impression
" <> Charisma.cue(cha), place_section(context))

      _cha ->
        place_section(context)
    end
  end

  defp join(cue, nil), do: cue
  defp join(cue, tells), do: cue <> "

" <> tells

  @spec place_section(map()) :: String.t() | nil
  def place_section(context) when is_map(context) do
    present = get_in(context, [:intent_context, "present_npcs"]) || []
    wis = get_in(context, [:world_state, "character", "stats", "WIS"])

    context
    |> Map.get(:session_id)
    |> states(present)
    |> overlay(context[:mind_step])
    |> then(&section(wis, &1))
  end

  defp overlay(states, %{character_id: slug} = step) when is_binary(slug) do
    deltas = step[:deltas] || %{}

    Enum.map(states, fn state ->
      if state.slug == slug do
        state
        |> Map.put(:mood, deltas[:mood] || state.mood)
        |> Map.put(:strategy, step[:strategy] || deltas[:strategy] || state.strategy)
        |> Map.put(:trust, deltas[:trust] || state.trust)
      else
        state
      end
    end)
  end

  defp overlay(states, _step), do: states

  @spec tells(term(), [map()]) :: [String.t()]
  def tells(wis, characters) when is_list(characters) do
    case band(wis) do
      :low -> []
      band -> characters |> Enum.map(&tell(&1, band)) |> Enum.reject(&is_nil/1)
    end
  end

  @spec section(term(), [map()]) :: String.t() | nil
  def section(wis, characters) do
    case tells(wis, characters) do
      [] ->
        nil

      lines ->
        "## What you notice\n" <>
          Enum.map_join(lines, "\n", &("- " <> &1)) <>
          "\nShow these tells in prose and body language; never mention numbers, labels or scores."
    end
  end

  defp tell(character, band) do
    name = character[:name] || "The character"

    case strong(character) || (band == :high && subtle(character)) do
      nil -> nil
      false -> nil
      text -> name <> " " <> text
    end
  end

  defp strong(%{strategy: "threaten_quietly"}), do: "is openly hostile."
  defp strong(%{mood: "angry"}), do: "is openly hostile."
  defp strong(%{mood: "cornered"}), do: "looks panicked."
  defp strong(%{mood: mood}) when mood in @strong_moods, do: "is visibly agitated."
  defp strong(_character), do: nil

  defp subtle(%{strategy: "leave"}), do: "seems about to walk out."

  defp subtle(%{strategy: strategy}) when strategy in @guarded_strategies,
    do: "hesitates, as if the topic is sensitive, and holds something back."

  defp subtle(%{mood: "guarded"} = character) do
    if low_trust?(character),
      do: "keeps a polite manner, but you sense little trust behind it.",
      else: "keeps a polite manner, but you sense a guarded purpose behind it."
  end

  defp subtle(%{mood: mood} = character) when mood in @calm_moods do
    if low_trust?(character),
      do: "keeps a polite manner, but you sense little trust behind it."
  end

  defp subtle(_character), do: nil

  defp low_trust?(%{trust: trust}) when is_number(trust), do: trust <= @low_trust
  defp low_trust?(_character), do: false
end
