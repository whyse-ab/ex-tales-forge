defmodule TalesForge.Game.Context.RecentTurns do
  @moduledoc """
  The recent exchange for the GM prompt (#848, #1096): stored player lines and
  replies, oldest first, grounded in stored replies only.

      iex> TalesForge.Game.Context.RecentTurns.text("Brenna", []) =~ "has not named it yet"
      true
      iex> TalesForge.Game.Context.RecentTurns.text("Brenna", [%{player: "Hi.", reply: "She nods."}]) =~ "Reply: She nods."
      true
  """

  import Ecto.Query

  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo

  @turns 4

  @grounded "These replies are everything the character has said to the player so far. " <>
              "If the player refers to someone or something said earlier that is not in them, " <>
              "the character says it has not named it yet."

  @no_turns "No turns have been told yet. " <>
              "If the player refers to someone or something said earlier, " <>
              "the character says it has not named it yet."

  @typedoc "One turn: the player's line and the reply."
  @type t :: %{player: String.t(), reply: String.t()}

  @spec section(map()) :: String.t()
  def section(context), do: text(label(context), load(context.session_id))

  @spec load(String.t()) :: [t()]
  def load(session_id) do
    Turn
    |> where([t], t.game_session_id == ^session_id)
    |> order_by([t], desc: t.turn_number)
    |> limit(@turns)
    |> select([t], %{player: t.player_action, reply: t.narrative})
    |> Repo.all()
    |> Enum.reverse()
  end

  @spec text(String.t() | nil, [t()]) :: String.t()
  def text(label, []), do: "#{heading(label)}\n#{@no_turns}"

  def text(label, turns) do
    lines = Enum.map_join(turns, "\n", &turn_line/1)

    "#{heading(label)} (oldest first, already told)\n#{lines}\n" <>
      "These replies are told: do not repeat their lines, gestures or phrases.\n#{@grounded}"
  end

  defp heading(nil), do: "## Recent exchange"
  defp heading(label), do: "## Recent exchange with #{label}"

  defp turn_line(%{player: player, reply: reply}),
    do: "- Player: #{String.trim(player || "")}\n  Reply: #{String.trim(reply || "")}"

  # The character the player asks: the name, or the handle of a stranger (decision 0065).
  defp label(%{npc_hooks: %{ask: %{npc: slug}}} = context) when is_binary(slug) do
    case context[:strangers] do
      %{^slug => %{"handle" => handle}} -> handle
      _ -> name(context[:cast], slug)
    end
  end

  defp label(_context), do: nil

  defp name(cast, slug) when is_map(cast) do
    case cast[slug] do
      %{name: name} when is_binary(name) -> name
      _ -> slug
    end
  end

  defp name(_cast, slug), do: slug
end
