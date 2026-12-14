defmodule TalesForge.LocationTurns do
  @moduledoc """
  Plays turns through the whole turn pipe, for the
  location tests. The intent is a reading (`{text, action_type, target}`)
  validated against the session's intent context, as Jev's is.
  """

  alias TalesForge.Game.Adapters
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Context
  alias TalesForge.Game.Gm
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Mechanics
  alias TalesForge.Game.Outcome
  alias TalesForge.Game.Place
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Reactions
  alias TalesForge.Game.Run
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Structs.GMStructuredResponse
  alias TalesForge.Game.Structs.IntentExtraction
  alias TalesForge.Game.Structs.SingleAction

  @doc "Plays one turn of `session_id` and returns `{turn, gm_prompt}`."
  @spec play(String.t(), {String.t(), atom(), String.t() | nil}) :: {Run.t(), String.t()}
  def play(session_id, {text, type, target}) do
    session = Sessions.get_session!(session_id)
    me = self()

    extraction = %IntentExtraction{
      overall_intent: text,
      actions: [%SingleAction{action_type: type, target: target, parameters: %{}}]
    }

    action = Intent.validate_player_action(extraction, Context.build_intent_context(session))

    adapters = %Adapters{
      gm: fn %TalesForge.AI.LLM.GmTurn{messages: messages} ->
        send(me, {:gm_prompt, Enum.map_join(messages, "\n", & &1.content)})
        {:ok, %GMStructuredResponse{narrative: "You go."}}
      end,
      stream: fn _id, _chunk -> :ok end
    }

    turn =
      {session, TalesForge.Game.Store.next_turn_number(session_id)}
      |> Run.new({text, action}, role: :playtest, adapters: adapters)
      |> PremiseCheck.Step.check()
      |> Mechanics.apply()
      |> Reactions.react()
      |> Place.settle()
      |> Prompt.build()
      |> Gm.narrate()
      |> Outcome.persist()

    receive do
      {:gm_prompt, prompt} -> {turn, prompt}
    after
      0 -> {turn, ""}
    end
  end
end
