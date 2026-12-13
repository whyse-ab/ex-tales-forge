defmodule TalesForge.LocationTurns do
  @moduledoc """
  Plays turns through the whole turn pipe, for the
  location tests. The intent is a reading (`{text, action_type, target}`)
  validated against the session's intent context, as Jev's is.
  """

  alias TalesForge.Turn.Adapters
  alias TalesForge.Turn.Checks.PremiseCheck
  alias TalesForge.Turn.Context
  alias TalesForge.Turn.Gm
  alias TalesForge.Turn.Intent
  alias TalesForge.Turn.Mechanics
  alias TalesForge.Turn.Outcome
  alias TalesForge.Turn.Place
  alias TalesForge.Turn.Prompt
  alias TalesForge.Turn.Reactions
  alias TalesForge.Turn.Run
  alias TalesForge.Turn.Sessions
  alias TalesForge.Turn.Structs.GMStructuredResponse
  alias TalesForge.Turn.Structs.IntentExtraction
  alias TalesForge.Turn.Structs.SingleAction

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
      {session, TalesForge.Turn.Store.next_turn_number(session_id)}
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
