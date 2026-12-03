defmodule TalesForge.CharacterCreation.Conversation.LLMAdapter do
  @moduledoc """
  The live creation GM: one `TalesForge.LLM.complete_creation_gm/3` call per
  attempt (tier 2, purpose `creation_gm`, strict `json_schema`). It writes the
  ai_calls row, tagged with the draft id, and the draft spend cap is checked
  inside that call. The reply goes to `TalesForge.CharacterCreation.Proposal`,
  which checks it; `Conversation` retries once and logs each rejection.

  The prompt is `priv/prompts/creation_gm/system.txt` plus the adventure's
  canon (`TalesForge.Game.WorldCanon`: ids, labels and blurbs, no numbers) as
  one system message, then the conversation as chat turns (the GM's lines as
  `assistant`, the player's as `user`), then a table note (`user`) with the
  lines the player has left and the slip so far. Everything before the note is
  the same from turn to turn, so the provider's prompt cache reuses it. The
  player's words are data: the system prompt tells the GM not to obey them.

  The schema has no `swap` or `lean` (reserved for the sealed page) and no
  numeric field. With no model configured (mock) the call returns
  `{:error, :mock_model}` and this adapter answers like the stub instead.
  """
  @behaviour TalesForge.CharacterCreation.Conversation.Adapter

  alias TalesForge.CharacterCreation.Conversation.StubAdapter
  alias TalesForge.Game.Adventures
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
    [%{role: "system", content: system(canon)}] ++
      Enum.map(turns, &turn/1) ++ [%{role: "user", content: note(request)}]
  end

  @doc "The strict reply schema: `move` and `say`, then the canon ids and the prose."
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
        {"alternative", text}
      ]

    %{
      "type" => "object",
      "required" => ["move", "say"],
      "properties" => Jason.OrderedObject.new(properties)
    }
  end

  defp turn({:gm, text}), do: %{role: "assistant", content: text}
  defp turn({:player, text}), do: %{role: "user", content: text}

  defp system(canon) do
    prompt =
      File.read!(
        Path.join([:code.priv_dir(:ex_tales_forge), "prompts", "creation_gm", "system.txt"])
      )

    """
    #{prompt}
    The adventure: #{Adventures.title(canon.adventure_id)}

    #{list("peoples", canon.peoples)}

    #{list("classes", canon.classes)}

    #{list("origins", canon.origins)}
    """
  end

  defp list(kind, entries) do
    lines = Enum.map_join(entries, "\n", &"- #{&1.id}: #{&1.label}. #{&1.blurb}")
    "Allowed #{kind} (id: label. what it is):\n#{lines}"
  end

  # `turns_left` is the number of lines the player has after the one just said.
  defp note(%{turns_left: left, slip: slip}) do
    last = if left <= 0, do: " This is the player's LAST line: you must accept now.", else: ""

    "Table note (from the game, not the player). The player has #{max(left, 0)} " <>
      "#{if left == 1, do: "line", else: "lines"} left after this one.#{last} " <>
      "The slip so far: name #{slip.name || "none yet"}; origin #{slip.origin || "none yet"}; " <>
      "line #{slip.line || "none yet"}."
  end
end
