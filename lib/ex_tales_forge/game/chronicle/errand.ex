defmodule TalesForge.Game.Chronicle.Errand do
  @moduledoc """
  Pure rules and Chronicle facts for keeper errands (decision 0158, #1356).
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle.Facts

  @min_trust -0.1
  @min_agreeableness 4
  @willing_moods ~w(calm warm cheerful guarded)

  @stoke_request ~r/\b(?:stoke|tend|poke|mend|feed|stir|build\s+up)\b.*\b(?:fire|hearth|fireplace|flames|embers)\b|\b(?:fire|hearth|fireplace)\b.*\b(?:stoke|tend|poke|mend|feed|stir|dying|low|cold)\b/iu

  @hearth_words ~w(hearth fire fireplace)

  @type decision_input :: %{
          required(:trust) => number(),
          required(:mood) => String.t() | nil,
          required(:in_inn?) => boolean(),
          required(:at_bar?) => boolean(),
          optional(:agreeableness) => number(),
          optional(:psyche) => map(),
          optional(:definition) => map()
        }

  @type decision :: {:agree, :willing} | {:refuse, atom()}

  @spec thresholds() :: %{
          min_trust: float(),
          min_agreeableness: pos_integer(),
          willing_moods: [String.t()]
        }
  def thresholds do
    %{
      min_trust: @min_trust,
      min_agreeableness: @min_agreeableness,
      willing_moods: @willing_moods
    }
  end

  @spec decide(decision_input()) :: decision()
  def decide(%{in_inn?: false}), do: {:refuse, :not_in_inn}
  def decide(%{at_bar?: false}), do: {:refuse, :not_at_bar}

  def decide(%{trust: trust, mood: mood} = input) when is_number(trust) do
    cond do
      mood not in @willing_moods -> {:refuse, :mood}
      trust < @min_trust -> {:refuse, :low_trust}
      agreeableness(input) < @min_agreeableness -> {:refuse, :psyche}
      true -> {:agree, :willing}
    end
  end

  defp agreeableness(%{agreeableness: value}) when is_number(value), do: value
  defp agreeableness(%{psyche: %{"agreeableness" => value}}) when is_number(value), do: value

  defp agreeableness(%{definition: %{} = definition}) do
    definition |> Characters.ocean_source() |> Map.get("agreeableness", 5)
  end

  defp agreeableness(_input), do: 5

  @spec stoke_request?(String.t() | nil) :: boolean()
  def stoke_request?(words) when is_binary(words), do: Regex.match?(@stoke_request, words)
  def stoke_request?(_words), do: false

  @spec hearth_fixture(map(), String.t() | nil) :: String.t() | nil
  def hearth_fixture(world, place_id) when is_map(world) and is_binary(place_id) do
    world
    |> get_in(["locations", place_id, "fixtures"])
    |> List.wrap()
    |> Enum.find(&hearth_name?/1)
  end

  def hearth_fixture(_world, _place_id), do: nil

  defp hearth_name?(fixture) when is_binary(fixture) do
    words = fixture |> String.downcase() |> String.split()
    Enum.any?(words, &(&1 in @hearth_words))
  end

  defp hearth_name?(_fixture), do: false

  @spec sent_fact(map()) :: map()
  def sent_fact(%{character: character, place: place, fixture: fixture, requested_by: req}) do
    %{
      "fact" => "errand",
      "status" => "sent",
      "character" => character,
      "place" => place,
      "fixture" => fixture,
      "requested_by" => req
    }
  end

  @spec reached_fact(map()) :: map()
  def reached_fact(%{
        character: character,
        place: place,
        fixture: fixture,
        player_present?: here?
      }) do
    %{
      "fact" => "reached",
      "character" => character,
      "place" => place,
      "fixture" => fixture,
      "player_present" => here?
    }
  end

  @spec open_errand([Facts.row()], String.t()) :: map() | nil
  def open_errand(rows, character) when is_list(rows) and is_binary(character) do
    Enum.reduce(rows, nil, &track_errand(&1, &2, character))
  end

  defp track_errand(
         %{
           kind: "chronicle.fact",
           payload: %{"fact" => "errand", "status" => "sent", "character" => who} = fact
         },
         _open,
         who
       ),
       do: fact

  defp track_errand(
         %{
           kind: "chronicle.fact",
           payload: %{"fact" => "reached", "character" => who, "fixture" => fixture}
         },
         %{"fixture" => open_fixture},
         who
       )
       when fixture == open_fixture,
       do: nil

  defp track_errand(_row, open, _who), do: open

  @spec recent_arrival([Facts.row()], String.t()) :: map() | nil
  def recent_arrival(rows, character) when is_list(rows) and is_binary(character) do
    rows
    |> Enum.reduce({nil, 0}, &track_arrival(&1, &2, character))
    |> case do
      {fact, said_after} when is_map(fact) and said_after <= 1 -> fact
      _other -> nil
    end
  end

  defp track_arrival(
         %{kind: "chronicle.fact", payload: %{"fact" => "reached", "character" => who} = fact},
         _acc,
         who
       ),
       do: {fact, 0}

  defp track_arrival(
         %{kind: "chronicle.fact", payload: %{"fact" => "said", "listener" => who}},
         {fact, said_after},
         who
       )
       when is_map(fact),
       do: {fact, said_after + 1}

  defp track_arrival(_row, acc, _who), do: acc

  @spec fixture_match?(String.t(), String.t()) :: boolean()
  def fixture_match?(target, fixture) when is_binary(target) and is_binary(fixture) do
    normalize(target) == normalize(fixture)
  end

  def fixture_match?(_target, _fixture), do: false

  defp normalize(text) do
    text
    |> String.downcase()
    |> String.trim()
    |> String.replace(~r/^(?:the|a|an)\s+/u, "")
    |> String.replace(~r/\s+/u, " ")
  end
end
