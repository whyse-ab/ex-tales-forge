defmodule TalesForge.Game.Context.Exchange do
  @moduledoc """
  The recent exchange between the player character and the NPC they talk to,
  for the GM prompt (#848). Each exchange is one stored turn: the player's
  line and the GM narration (the NPC's reply). Oldest first.

  The NPC is the one the player asks this turn (`npc_hooks.ask`). The
  section shows the last four turns of the session. The game owns this history (decision 0017); `TalesForge.AI.Jev`
  keeps its own window.

      iex> TalesForge.Game.Context.Exchange.text("Brenna", [])
      nil
      iex> TalesForge.Game.Context.Exchange.text("Brenna", [%{player: "Hi.", reply: "She nods."}]) =~ "Reply: She nods."
      true
  """

  import Ecto.Query

  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo

  @exchanges 4

  @typedoc "One exchange: the player's line and the reply."
  @type t :: %{player: String.t(), reply: String.t()}

  @doc "The section for the GM context `context`, or nil before the first turn."
  @spec section(map()) :: String.t() | nil
  def section(context), do: text(label(context), load(context.session_id))

  @doc "The last #{@exchanges} turns of the session, oldest first."
  @spec load(String.t()) :: [t()]
  def load(session_id) do
    Turn
    |> where([t], t.game_session_id == ^session_id)
    |> order_by([t], desc: t.turn_number)
    |> limit(@exchanges)
    |> select([t], %{player: t.player_action, reply: t.narrative})
    |> Repo.all()
    |> Enum.reverse()
  end

  @doc "The section text with the NPC label `label` (nil: no NPC is asked), or nil when there are no exchanges."
  @spec text(String.t() | nil, [t()]) :: String.t() | nil
  def text(_label, []), do: nil

  def text(label, exchanges) do
    lines =
      Enum.map_join(exchanges, "\n", fn e ->
        "- Player: #{String.trim(e.player || "")}\n  Reply: #{String.trim(e.reply || "")}"
      end)

    "## Recent exchange#{if label, do: " with #{label}"} (oldest first, already told)\n" <>
      lines <> "\nThese replies are told: do not repeat their lines, gestures or phrases."
  end

  # The NPC the player asks, as the character knows them: the name, or the
  # handle of a stranger (decision 0065).
  defp label(context) do
    with slug when is_binary(slug) <- get_in(context, [:npc_hooks, :ask, :npc]) do
      case Map.get(Map.get(context, :strangers) || %{}, slug) do
        %{"handle" => handle} -> handle
        _ -> name(Map.get(context, :cast) || %{}, slug)
      end
    end
  end

  # The cast maps each slug to its character.
  defp name(cast, slug) do
    case cast[slug] do
      %{name: name} when is_binary(name) -> name
      _ -> slug
    end
  end
end
