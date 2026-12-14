defmodule TalesForge.Game.Effects do
  @moduledoc """
  The IO of a turn (`TalesForge.Game.Turn.State`). The stages call these functions
  and do no other IO, so a test gives plain functions instead of mocks.

    * `npc` — the NPC reactions (`TalesForge.Characters.Reactions.react/1`; the
      Jev call with its timeout, `NPC_REACTIONS_TIMEOUT_MS`, default 600 ms);
    * `gm` — the GM call (`TalesForge.AI.LLM.complete_turn/1`);
    * `stream` — gets each GM text chunk (`{:turn_stream, chunk}` on the
      session topic);
    * `profiles` — the present NPCs for the noticed details
      (`TalesForge.Characters.notice_profiles/2`; only with `SKILL_DETAIL_LEVEL=on`);
    * `store` — persists the turn and signals
      (the persist step, `TalesForge.Game.Records.Persist.persist/1`);
    * `fighter` — the combat fighter of one NPC
      (`TalesForge.Characters.combat_profile/2`);
    * `character_rules` — the character defaults rules of an adventure, for
      a minor foe (`TalesForge.Characters.rules/1`).
  """

  defstruct npc: &TalesForge.Characters.Reactions.react/1,
            gm: &TalesForge.AI.LLM.complete_turn/1,
            stream: &__MODULE__.broadcast/2,
            profiles: &TalesForge.Characters.notice_profiles/2,
            store: &TalesForge.Game.Records.Persist.persist/1,
            fighter: &TalesForge.Characters.combat_profile/2,
            character_rules: &TalesForge.Characters.rules/1

  @type t :: %__MODULE__{
          npc: (TalesForge.Characters.Reactions.Moment.t() -> [map()]),
          gm: function(),
          stream: (String.t(), String.t() -> term()),
          profiles: (String.t(), [String.t()] -> [map()]),
          store: (TalesForge.Game.Records.Persist.t() -> {:ok, map()} | {:error, term()}),
          fighter: (String.t(), String.t() -> map() | nil),
          character_rules: (String.t() | nil -> map())
        }

  @doc "The default `stream` adapter: broadcasts the chunk on the session topic."
  @spec broadcast(String.t(), String.t()) :: :ok | {:error, term()}
  def broadcast(session_id, chunk),
    do: TalesForge.Game.Sessions.PubSub.broadcast(session_id, {:turn_stream, chunk})
end
