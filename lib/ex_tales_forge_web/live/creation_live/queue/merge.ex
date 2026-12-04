defmodule TalesForgeWeb.CreationLive.Queue.Merge do
  @moduledoc """
  The merge of a GM answer with what the player changed while it was
  thinking (`TalesForgeWeb.CreationLive.Queue.merge/3`).
  """

  alias TalesForge.CharacterCreation.{Declined, Draft, Parts}

  @type opts :: %{
          required(:answered) => Draft.t(),
          required(:current) => Draft.t(),
          required(:from) => non_neg_integer(),
          optional(:asked_parts) => Parts.t()
        }

  @doc """
  The GM's `answered` draft with the waiting lines after the first `from`,
  the player's parts and tweaks, and `current.declined`. GM parts whose
  value is declined are dropped. A part present in `asked_parts` (the
  parts when the GM was asked) and missing from `current` was cleared
  while the GM was thinking, and stays clear even if the answer fills a
  new value.
  """
  @spec run(opts()) :: {Draft.t(), non_neg_integer()}
  def run(%{answered: answered, current: current, from: from} = opts) do
    {talk, lines} = talk(answered.conversation, current.conversation, from)
    declined = current.declined || %{}

    parts =
      parts(%{
        answered: answered.parts,
        current: current.parts,
        declined: declined,
        asked: opts[:asked_parts] || %{}
      })

    {%{
       answered
       | conversation: talk,
         parts: parts,
         declined: declined,
         adjustments: current.adjustments
     }, lines}
  end

  defp talk(answered, current, from) do
    extra = Enum.drop(current.turns, from)
    lines = Enum.count(extra, &match?({:player, _}, &1))

    talk = %{
      answered
      | turns: answered.turns ++ extra,
        player_turns: answered.player_turns + lines
    }

    {talk, lines}
  end

  defp parts(%{answered: answered, current: current, declined: declined, asked: asked}) do
    owned = Map.filter(current, fn {_key, part} -> part.set_by in [:player, :tweak] end)
    gm = answered |> Declined.drop_gm(declined) |> Map.drop(Map.keys(asked) -- Map.keys(current))
    current |> Map.merge(gm) |> Map.merge(owned)
  end
end
