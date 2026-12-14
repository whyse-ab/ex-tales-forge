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
  def render(ctx),
    do:
      TalesForge.Game.Rules.SkillSplit.rules_text(
        ctx.data.rules,
        TalesForge.AI.Prompt.Ctx.flag?(ctx, :skill_split)
      )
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
  def render(ctx), do: TalesForge.Game.Context.character_sheet(ctx.data.world_state)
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
        dialogue_memory: get_in(ctx.data, [:world_state, "npc_memory"]),
        character: get_in(ctx.data, [:world_state, "character", "name"]),
        first_meeting: TalesForge.AI.Prompt.Ctx.flag?(ctx, :npc_first_meeting),
        stock: Map.get(ctx.data.intent_context, "npc_stock", %{}),
        told: Map.get(ctx.data, :hooks_told)
      )
end

defmodule TalesForge.AI.Prompt.Sections.WorldFacts do
  @moduledoc """
  The facts of the world agents for this turn (`TalesForge.World`).

      iex> TalesForge.AI.Prompt.Sections.WorldFacts.text([])
      nil
  """
  use TalesForge.AI.Prompt.Section, id: :world_facts, slot: :turn

  @impl true
  def render(ctx), do: text(Map.get(ctx.data, :world_facts))

  @doc "The section for the collected agents, within the budget, or nil."
  @spec text([TalesForge.World.agent()] | nil) :: String.t() | nil
  def text(nil), do: nil

  def text(agents) do
    case TalesForge.World.prompt_lines(agents) do
      [] -> nil
      lines -> Enum.join(["## World facts (true in this world; keep to them)" | lines], "\n")
    end
  end
end

defmodule TalesForge.AI.Prompt.Sections.Prices do
  @moduledoc """
  The server prices for this turn (`TalesForge.World.prices/3`).

      iex> TalesForge.AI.Prompt.Sections.Prices.text([])
      nil
  """
  use TalesForge.AI.Prompt.Section, id: :prices, slot: :turn

  @impl true
  def render(ctx), do: text(Map.get(ctx.data, :price_lines))

  @doc "The section for the price lines, or nil."
  @spec text([String.t()] | nil) :: String.t() | nil
  def text(nil), do: nil
  def text([]), do: nil

  def text(lines),
    do:
      Enum.join(
        [
          "## Prices this turn (from the server; use these exact amounts)"
          | Enum.map(lines, &("- " <> &1))
        ],
        "\n"
      )
end

defmodule TalesForge.AI.Prompt.Sections.CharacterReactions do
  @moduledoc """
  The NPC reactions of this turn (`TalesForge.Characters.Reactions`). One short
  typed line per NPC, e.g. `- Brenna Holt — wary (0.7), stance cool, confidence 0.8`.

      iex> TalesForge.AI.Prompt.Sections.CharacterReactions.text([])
      nil
  """
  use TalesForge.AI.Prompt.Section, id: :npc_reactions, slot: :turn

  @impl true
  def render(ctx), do: text(Map.get(ctx.data, :npc_reactions))

  @doc "The section for the reactions, or nil."
  @spec text([map()] | nil) :: String.t() | nil
  def text(nil), do: nil
  def text([]), do: nil

  def text(reactions) do
    lines =
      Enum.map_join(reactions, "\n", fn r ->
        "- #{r["name"]} — #{r["emotion"]} (#{fmt(r["intensity"])}), stance #{r["stance"]}, confidence #{fmt(r["confidence"])}"
      end)

    "## NPC reactions (this moment)\n" <> lines
  end

  defp fmt(nil), do: "?"
  defp fmt(x) when is_float(x), do: :erlang.float_to_binary(Float.round(x, 1), decimals: 1)
  defp fmt(x), do: to_string(x)
end

defmodule TalesForge.AI.Prompt.Sections.DialogueMemory do
  @moduledoc """
  The memory of the present NPCs (`TalesForge.Characters.Memory.Dialogue`): the last
  lines each NPC spoke.
  """
  use TalesForge.AI.Prompt.Section, id: :npc_memory, slot: :turn

  alias TalesForge.Characters.Memory.Dialogue

  @impl true
  def render(%{data: data}) do
    text(
      get_in(data, [:world_state, "npc_memory"]),
      Dialogue.present_npcs(Map.get(data, :intent_context))
    )
  end

  @doc "The section for the memory of `npcs`, or nil when it is empty."
  @spec text(map() | nil, [Dialogue.npc()]) :: String.t() | nil
  def text(memory, npcs) do
    blocks =
      for npc <- npcs, lines = Map.get(memory || %{}, npc.id, []), lines != [] do
        "#{hd(npc.names)}:\n" <> Enum.map_join(lines, "\n", &"- \"#{&1}\"")
      end

    if blocks != [],
      do:
        "## NPC dialogue memory (the last lines each NPC spoke; do not repeat these lines)\n" <>
          Enum.join(blocks, "\n")
  end
end

defmodule TalesForge.AI.Prompt.Sections.Gestures do
  @moduledoc """
  The gestures the GM used in recent turns (`TalesForge.Game.Checks.Gestures`).

      iex> TalesForge.AI.Prompt.Sections.Gestures.text([])
      nil
  """
  use TalesForge.AI.Prompt.Section, id: :gestures, slot: :turn

  @impl true
  def render(ctx), do: text(Map.get(ctx.data, :recent_gestures))

  @doc "The section listing spent gestures, or nil when there are none."
  @spec text([TalesForge.Game.Checks.Gestures.t()] | nil) :: String.t() | nil
  def text(nil), do: nil
  def text([]), do: nil

  def text(gestures) do
    lines = Enum.map_join(gestures, "\n", &"- #{&1.phrase}")

    "## Gestures already used (recent turns)\n" <>
      lines <>
      "\nThese are spent: do not use them again, nor the same motion with the same body part or prop."
  end
end

defmodule TalesForge.AI.Prompt.Sections.SceneNow do
  @moduledoc false
  use TalesForge.AI.Prompt.Section, id: :scene_now, slot: :turn

  @impl true
  def render(ctx), do: TalesForge.Game.Context.scene_now_section(ctx.data)
end

defmodule TalesForge.AI.Prompt.Sections.OutcomeRecord do
  @moduledoc """
  The outcome record of the turn (`TalesForge.Game.OutcomeRecord`). The GM
  narrates each accepted and each rejected action, and states no coin or item
  change that the record does not contain.

      iex> TalesForge.AI.Prompt.Sections.OutcomeRecord.text(nil)
      nil
  """
  use TalesForge.AI.Prompt.Section, id: :outcome_record, slot: :turn

  alias TalesForge.Game.OutcomeRecord

  @impl true
  def render(ctx), do: text(Map.get(ctx.data, :outcome_record))

  @doc "The section for the record, or nil when there is no record."
  @spec text(OutcomeRecord.t() | nil) :: String.t() | nil
  def text(nil), do: nil

  def text(record) do
    """
    ## Outcome record (booked by the server)
    The server booked this turn. #{OutcomeRecord.rejection_template()} State no coin amount, item gain or item loss that this record does not contain. Use this location and this time.
    #{Enum.map_join(OutcomeRecord.prompt_lines(record), "\n", &("- " <> &1))}
    """
  end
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

defmodule TalesForge.AI.Prompt.Sections.SkillSplit do
  @moduledoc """
  The parts of a skill split, with the level, the roll and the result of
  each part (`TalesForge.Game.Rules.SkillSplit.prompt_section/1`). Only with
  `SKILL_SPLIT=on`.
  """
  use TalesForge.AI.Prompt.Section, id: :skill_split, slot: :turn

  @impl true
  def render(ctx),
    do: TalesForge.Game.Rules.SkillSplit.prompt_section(Map.get(ctx.data, :mechanical))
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
      Jason.encode!(PlayerAction.encode(data.player_action), pretty: true) <>
      "\n\nAction handler result:\n" <>
      Jason.encode!(handler_payload(data.handler), pretty: true)
  end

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

defmodule TalesForge.AI.Prompt.Sections.NoticedDetails do
  @moduledoc """
  What the character notices this turn (`TalesForge.Game.Notice.Detail`,
  `SKILL_DETAIL_LEVEL=on`). At most 3 lines.

      iex> TalesForge.AI.Prompt.Sections.NoticedDetails.text(nil)
      nil
      iex> TalesForge.AI.Prompt.Sections.NoticedDetails.text(%{level: :low, details: []}) =~ "Tunnel vision"
      true
  """
  use TalesForge.AI.Prompt.Section, id: :noticed_details, slot: :turn

  @impl true
  def render(ctx), do: text(Map.get(ctx.data, :noticed))

  @doc "The section for a notice (`level`, `details`), or nil."
  @spec text(%{level: atom(), details: [String.t()]} | nil) :: String.t() | nil
  def text(nil), do: nil

  def text(%{level: :low}),
    do:
      "## Noticing (low)\nTunnel vision and time pressure: the character sees only the main threat or task. Tell no hidden detail."

  def text(%{level: level, details: details}) do
    focus = if level == :high, do: "Calm focus", else: "Some focus"

    body =
      case details do
        [] ->
          "#{focus}, but there is nothing hidden to notice. Tell no hidden detail."

        _ ->
          "#{focus}: weave these true details into the story (no \"You notice\" line): " <>
            Enum.join(details, " ") <> "\nTell no other hidden fact."
      end

    "## Noticing (#{level})\n" <> body
  end
end

defmodule TalesForge.AI.Prompt.Sections.CharacterMemory do
  @moduledoc """
  What the present NPCs recall from earlier scenes, by association
  (`TalesForge.Characters.recall_for_prompt/3`, board card fc3c9371). Renders
  nothing when no one present recalls anything.
  """
  use TalesForge.AI.Prompt.Section, id: :character_memory, slot: :turn

  @impl true
  def render(ctx) do
    TalesForge.Characters.recall_for_prompt(
      ctx.data.session_id,
      Map.get(ctx.data, :world_state) || %{},
      Map.get(ctx.data.intent_context, "present_npcs", [])
    )
  end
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
