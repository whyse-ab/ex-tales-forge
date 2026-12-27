defmodule TalesForge.AI.Prompt.Sections do
  @moduledoc """
  The sections of the narration prompts (GM turn and scene). Each module is
  one `TalesForge.AI.Prompt.Section`; `TalesForge.AI.Prompt.Profile` lists them
  per call type, in prompt order.
  """
end

defmodule TalesForge.AI.Prompt.Sections.Narrator do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :narrator, slot: :static

  @impl true
  def render(_ctx), do: TalesForge.AI.Prompt.Files.narrator_system()
end

defmodule TalesForge.AI.Prompt.Sections.Rules do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :rules, slot: :static

  @impl true
  def render(ctx), do: ctx.data.rules
end

defmodule TalesForge.AI.Prompt.Sections.Task do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :task, slot: :static

  @impl true
  def render(ctx),
    do:
      if(ctx.call == :scene,
        do: TalesForge.AI.Prompt.Files.scene_system(),
        else: TalesForge.AI.Prompt.Files.gm_system(ctx.role)
      )
end

defmodule TalesForge.AI.Prompt.Sections.CharacterSheet do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :character_sheet, slot: :session

  @impl true
  def render(ctx), do: TalesForge.Game.Context.sheet_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.Opening do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :opening, slot: :session

  @impl true
  def render(ctx),
    do: TalesForge.Game.Context.opening_section(Map.get(ctx.data, :opening_scene))
end

defmodule TalesForge.AI.Prompt.Sections.PerceivedFacts do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :perceived_facts, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.perceived_facts_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.IntentContext do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :intent_context, slot: :turn

  @impl true
  def render(ctx), do: ctx.data.formatted_intent
end

defmodule TalesForge.AI.Prompt.Sections.Characters do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :npcs, slot: :turn

  @impl true
  def render(ctx),
    do:
      TalesForge.Characters.gm_sections(
        ctx.data.session_id,
        Map.get(ctx.data.intent_context, "present_npcs", []),
        ask: get_in(ctx.data, [:npc_hooks, :ask]),
        strangers: Map.get(ctx.data, :strangers)
      )
end

defmodule TalesForge.AI.Prompt.Sections.RecentTurns do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :recent_turns, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.recent_turns_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.SceneNow do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :scene_now, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.scene_now_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.Memories do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :memories, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.memories_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.Leave do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :leave, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.leave_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.FirstImpression do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :first_impression, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.first_impression_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.WisTells do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :wis_tells, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Characters.wis_tell_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.Interjection do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :interjection, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.interjection_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.Clues do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :clues, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.clues_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.Premise do
  @moduledoc """
  The claims in the player's words that the session state contradicts
  (`data[:premise_findings]`, from `TalesForge.Game.Checks.PremiseCheck`), with a
  short correction each.

      iex> TalesForge.AI.Prompt.Sections.Premise.text([])
      nil
  """
  use TalesForge.AI.Prompt.Section, id: :premise, slot: :turn

  @impl true
  def render(ctx), do: text(Map.get(ctx.data, :premise_findings))

  @doc "The GM note for `findings`, or nil when there are none."
  @spec text([TalesForge.Game.Checks.PremiseCheck.finding()] | nil) :: String.t() | nil
  def text(nil), do: nil
  def text([]), do: nil

  def text(findings) do
    lines = Enum.map_join(findings, "\n", &("- " <> &1.correction))

    """
    ## Player claims the state doesn't back
    The server owns the inventory, the coins and what has happened. These claims in the player's words are not true in this session. The character may believe or say them, but the world doesn't change: don't narrate them as true, don't let anyone accept them, and play the action from what is actually there.
    #{lines}
    """
  end
end

defmodule TalesForge.AI.Prompt.Sections.Combat do
  @moduledoc """
  The combat exchange that the server rolled: who attacked whom, both rolls,
  both results and the wounds (`TalesForge.Game.Rules.Combat.prompt_section/1`).
  Renders nothing on a turn without an exchange.
  """
  use TalesForge.AI.Prompt.Section, id: :combat, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Rules.Combat.prompt_section(Map.get(ctx.data, :combat))
end

defmodule TalesForge.AI.Prompt.Sections.Fallen do
  @moduledoc """
  The dead and the downed people of the session's cast
  (`TalesForge.Game.Rules.Combat.fallen_section/2`). Empty when nobody is dead or
  down.
  """
  use TalesForge.AI.Prompt.Section, id: :fallen, slot: :turn

  @impl true
  def render(ctx),
    do:
      TalesForge.Game.Rules.Combat.fallen_section(
        Map.get(ctx.data, :world_state),
        Map.get(ctx.data, :cast)
      )
end

defmodule TalesForge.AI.Prompt.Sections.RestGrowth do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :rest_growth, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.rest_growth_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.PlayerRequest do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :player_request, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.player_request_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.GmTurnAction do
  @moduledoc false
  # The tail of a GM turn: the server bounds, the validated player action and
  # the handler result. It follows the turn sections with no separator.
  use TalesForge.AI.Prompt.Section, id: :gm_turn_action, slot: :turn

  alias TalesForge.Game.Actions.ActionResult
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Context

  @impl true
  def glue, do: ""

  @impl true
  def render(%{data: data}), do: Context.mechanical_bounds(data.mechanical) <> tail(data)

  # An unclear turn (`TalesForge.Game.Intent.Clarify`): nothing happened, so the
  # tail has no action to answer and no handler result. The question in the
  # player-request section above is all the GM voices (Gorim session
  # c716026a: the action tail made the GM narrate a payment that never moved).
  defp tail(%{player_action: %PlayerAction{clarify: %{}}, turn_number: n}),
    do: "\n\nUnclear player action (turn #{n}): nothing happened; voice only the question above."

  defp tail(data) do
    "\n\nValidated player action (turn #{data.turn_number}), to answer now in the story:\n" <>
      Jason.encode!(plain(PlayerAction.encode(data.player_action), data), pretty: true) <>
      "\n\nAction handler result:\n" <>
      Jason.encode!(plain(handler_payload(data.handler), data), pretty: true)
  end

  defp plain(value, data), do: TalesForge.AI.Prompt.PlainPlaces.plain_places(value, data)

  defp handler_payload(%ActionResult{} = handler) do
    hints = handler.state_hints || %{}

    %{
      "reason" => hints["reason"],
      "trade" => trade_line(hints["trade"]),
      "self_check" => hints["self_check"]
    }
    |> Map.filter(fn {_key, hint} -> is_binary(hint) end)
    |> Map.merge(%{
      "handler" => handler.handler,
      "skill" => handler.skill,
      "target" => handler.target,
      "notes" => handler.notes
    })
  end

  # The board's decision on a buy or a sale (`TalesForge.Game.Resolution.trade_outcome/2`):
  # the GM narrates that outcome and no other.
  defp trade_line(%{"status" => "done", "detail" => detail}),
    do:
      "The server made this trade: #{detail}. The item and the coins have changed hands; " <>
        "narrate it as done, and the trader does not refuse it."

  defp trade_line(%{"status" => "refused", "detail" => detail}),
    do:
      "The server refused this trade: #{detail} No item and no coins changed hands; " <>
        "narrate no payment and no handover, and name no price or goods the reason does not."

  defp trade_line(%{"status" => "offered", "detail" => detail}),
    do:
      "The server quotes: #{detail}. Nothing changed hands; " <>
        "narrate the quote and wait for the player's answer, with no payment and no handover."

  defp trade_line(%{"status" => "counter", "detail" => detail}),
    do:
      "The server did not take the price the player named; the trader's price stands: #{detail}. " <>
        "Nothing changed hands; voice her answer with her price and wait for the player's, " <>
        "with no payment and no handover."

  defp trade_line(%{"status" => "options", "detail" => detail}),
    do:
      "The server listed these options from stock: #{detail}. Nothing changed hands; " <>
        "voice them as a counter-question and wait for the player's pick, " <>
        "with no payment and no handover."

  defp trade_line(%{"status" => "declined", "detail" => detail}),
    do:
      "The player declined the offer (#{detail}). No item and no coins changed hands; " <>
        "narrate no payment and no handover."

  defp trade_line(_trade), do: nil
end

defmodule TalesForge.AI.Prompt.Sections.StateFacts do
  @moduledoc """
  The character's coins and pack (`TalesForge.Game.Checks.StateFacts`), with the rule
  to answer the player's questions about them from these facts.
  """
  use TalesForge.AI.Prompt.Section, id: :state_facts, slot: :turn

  alias TalesForge.Game.Checks.StateFacts

  @impl true
  def render(ctx) do
    facts = StateFacts.build(get_in(ctx.data, [:world_state, "character"]) || %{})

    Enum.join(
      [
        "## Your character now (from the server; when the player asks about their " <>
          "own coins or pack, answer from these facts and do not invent)"
        | Enum.map(StateFacts.lines(facts), &("- " <> &1))
      ],
      "\n"
    ) <> "\n"
  end
end

defmodule TalesForge.AI.Prompt.Sections.Surroundings do
  @moduledoc """
  What the character sees around it, from the location grid
  (`data[:surroundings]`, `TalesForge.World.surroundings/1`).

      iex> TalesForge.AI.Prompt.Sections.Surroundings.text(nil)
      nil
  """
  use TalesForge.AI.Prompt.Section, id: :surroundings, slot: :turn

  @impl true
  def render(ctx), do: text(Map.get(ctx.data, :surroundings))

  @doc "The GM note for the surroundings lines, or nil when there are none."
  @spec text(String.t() | nil) :: String.t() | nil
  def text(lines) when is_binary(lines) and lines != "" do
    """
    ## Around the character (from the map)
    Where things are, relative to the way the character faces, in metres. Narrate from it; don't move or invent fixtures.
    #{lines}
    """
  end

  def text(_lines), do: nil
end
