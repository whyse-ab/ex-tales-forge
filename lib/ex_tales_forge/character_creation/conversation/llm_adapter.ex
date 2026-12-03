defmodule TalesForge.CharacterCreation.Conversation.LLMAdapter do
  @moduledoc """
  The live creation GM: one `TalesForge.LLM.complete_creation_gm/3` call per
  attempt (tier 2, purpose `creation_gm`, strict `json_schema`). It writes the
  ai_calls row, tagged with the draft id, and the draft spend cap is checked
  inside that call. The reply goes to `TalesForge.CharacterCreation.Proposal`,
  which checks it; `Conversation` retries once and logs each rejection.

  The prompt (`Conversation.Prompt`) is `priv/prompts/creation_gm/system.txt`
  plus the adventure's canon (`TalesForge.Game.WorldCanon`: ids, labels and
  blurbs, no numbers) and an example built from its own labels, as one system
  message, then the conversation as chat turns (the GM's lines as `assistant`,
  the player's as `user`), then a table note (`user`) with the lines the
  player has left and what the parts and the slip hold. Everything before the
  note is the same from turn to turn, so the provider's prompt cache reuses
  it. The player's words are data: the system prompt tells the GM not to obey
  them.

  The schema has no numeric field. The stat and OCEAN leanings
  (`TalesForge.CharacterCreation.Leanings`) are nullable strings with an enum
  of words. With no model configured (mock) the call returns
  `{:error, :mock_model}` and this adapter answers like the stub instead.
  """
  @behaviour TalesForge.CharacterCreation.Conversation.Adapter

  alias TalesForge.CharacterCreation.Conversation.{Prompt, StubAdapter}
  alias TalesForge.CharacterCreation.Leanings
  alias TalesForge.LLM

  @impl true
  def propose(request) do
    case LLM.complete_creation_gm(messages(request), schema(), draft_id: request.draft_id) do
      {:error, :mock_model} -> StubAdapter.propose(request)
      result -> result
    end
  end

  @doc "The chat messages of one call (see the moduledoc)."
  @spec messages(map()) :: [%{role: String.t(), content: String.t()}]
  def messages(%{canon: canon, turns: turns} = request) do
    [%{role: "system", content: Prompt.system(canon)}] ++
      Enum.map(turns, &turn/1) ++ [%{role: "user", content: Prompt.note(request)}]
  end

  @doc "The strict reply schema: `move` and `say`, then the canon ids, the prose and the leanings."
  @spec schema() :: map()
  def schema do
    text = %{"type" => ["string", "null"]}

    properties =
      [
        {"move", %{"type" => "string", "enum" => ["accept", "ask", "refuse"]}},
        {"say", %{"type" => "string"}},
        {"name", text},
        {"people", text},
        {"class", text},
        {"origin", text},
        {"line", text},
        {"paragraph", text},
        {"appearance", text},
        {"personality", text},
        {"alternative", text}
      ] ++ Leanings.schema()

    %{
      "type" => "object",
      "required" => ["move", "say"],
      "properties" => Jason.OrderedObject.new(properties)
    }
  end

  defp turn({:gm, text}), do: %{role: "assistant", content: text}
  defp turn({:player, text}), do: %{role: "user", content: text}
end
