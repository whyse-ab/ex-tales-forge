defmodule TalesForge.CharacterCreation.Conversation.LLMAdapter do
  @moduledoc """
  The live creation GM: one `TalesForge.LLM.complete_creation_gm/3` call per
  attempt (tier 2, purpose `creation_gm`, strict `json_schema`). It writes the
  ai_calls row, tagged with the draft id, and the draft spend cap is checked
  inside that call. The reply goes to `TalesForge.CharacterCreation.Proposal`,
  which checks it; `Conversation` retries once and logs each rejection.

  The prompt (`Conversation.Prompt`) is `priv/prompts/creation_gm/system.txt`
  plus the adventure's canon (`TalesForge.Game.WorldCanon`: ids, labels and
  blurbs, no numbers) as one system message, then only the last lines of the
  talk as separate `assistant` and `user` messages, one line each
  (`Conversation.Prompt.Recent`), then a table note (`user`) with the parts
  and the page text (`Conversation.Prompt`). The system message is the same from
  turn to turn, so the provider's prompt cache reuses it. The size stays
  bounded, so the cost of a line stays flat. The player's words are data: they
  never join the system message or the note, and the system prompt tells the
  GM not to obey them.

  The schema has no numeric field. The stat and OCEAN leanings
  (`TalesForge.CharacterCreation.Leanings`) are nullable strings with an enum
  of words. With no model configured (mock) the call returns
  `{:error, :mock_model}` and this adapter answers like the stub instead.
  """
  @behaviour TalesForge.CharacterCreation.Conversation.Adapter

  alias TalesForge.CharacterCreation.Conversation.{Prompt, StubAdapter}
  alias TalesForge.CharacterCreation.{Leanings, Pronouns}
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
  defdelegate messages(request), to: Prompt

  @doc "The strict reply schema: `say`, then the canon ids, the prose and the leanings. No move."
  @spec schema() :: map()
  def schema do
    text = %{"type" => ["string", "null"]}

    properties =
      [
        {"say", %{"type" => "string"}},
        {"name", text},
        {"pronouns", %{"type" => ["string", "null"], "enum" => Pronouns.chips() ++ [nil]}},
        {"people", text},
        {"class", text},
        {"origin", text},
        {"paragraph", text},
        {"appearance", text},
        {"personality", text}
      ] ++ Leanings.schema()

    %{
      "type" => "object",
      "required" => ["say"],
      "properties" => Jason.OrderedObject.new(properties)
    }
  end
end
