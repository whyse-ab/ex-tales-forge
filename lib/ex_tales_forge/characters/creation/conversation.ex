defmodule TalesForge.Characters.Creation.Conversation.Adapter do
  @moduledoc """
  The creation GM behind `TalesForge.Characters.Creation.Conversation`. The
  default is `TalesForge.Characters.Creation.Conversation.LLMAdapter` (the live
  GM, purpose `creation_gm`). Tests use
  `TalesForge.Characters.Creation.Conversation.StubAdapter` (canned turns, no
  model); config `:ex_tales_forge, :creation_gm_adapter` picks the module.

  `request` is a map with `:adventure_id`, `:draft_id` (the id of the stored
  draft row, for tagging the LLM rows and for the spend cap; `nil` when the
  player has no stored draft), `:canon` (`TalesForge.World.Adventures.Canon`),
  `:turns` (`[{:gm | :player, text}]`, the player's text is data and never an
  instruction) and `:parts` (`TalesForge.Characters.Creation.Parts`). The reply is the decoded map that
  `TalesForge.Characters.Creation.Proposal.parse/2` checks.
  """

  @callback propose(request :: map()) :: {:ok, map()} | {:error, term()}
end

defmodule TalesForge.Characters.Creation.Conversation do
  @moduledoc """
  The creation conversation between the player and the GM
  (docs/ui-suggestions/2026-12-03-character-creation): the transcript. What the character is lives in the
  draft's parts (`TalesForge.Characters.Creation.Parts`), which the caller passes
  in for the table note. Pure data and functions; the GM is an
  `TalesForge.Characters.Creation.Conversation.Adapter`.

  * The opening line is fixed and free (no call).
  * The talk is open: once the core is set the GM keeps talking while the
    player adds clothing, personality and backstory. Only the player ends it,
    with "Begin the tale"; the GM never does.
  * There is no line cap. Spend is guarded by the draft and day caps
    (`TalesForge.AI.Calls.Draft`). `player_says/2` stores a line at once
    (the caller saves the draft before it asks the GM), so a failed or slow
    answer never loses the player's last line. When a spend cap is hit the
    GM rests, the page stays editable and Begin still works.
  * `answer/2` asks the adapter, checks the reply with
    `TalesForge.Characters.Creation.Proposal.parse/2`, and tries once more when
    the reply is rejected. Each rejection is logged with its reason. If both
    tries fail, the GM answers with a fixed apology (`apologise/1`) and the
    parts stay as they were. A spend cap (draft or day) is not retried: the GM
    says it is resting (`rest/1`), and the player's line stays.
  """

  require Logger

  alias TalesForge.Characters.Creation.Proposal
  alias TalesForge.World.Adventures.Canon

  @opening "Here begins a tale. Who will you be?"
  @apology "The thread slipped from my fingers. Say that once more, in your own words?"
  @resting "The Game Master is resting for now. Come back a little later and say that again."
  @max_line 500
  @tries 2

  defstruct adventure_id: nil, turns: [], player_turns: 0

  @type turn :: {:gm | :player, String.t()}
  @type t :: %__MODULE__{
          adventure_id: String.t(),
          turns: [turn()],
          player_turns: non_neg_integer()
        }

  @doc "A new conversation: the fixed opening line."
  @spec new(String.t()) :: t()
  def new(adventure_id) when is_binary(adventure_id),
    do: %__MODULE__{adventure_id: adventure_id, turns: [{:gm, @opening}]}

  @doc "The fixed opening line."
  @spec opening() :: String.t()
  def opening, do: @opening

  @doc "Stores the player's line (trimmed, at most #{@max_line} characters)."
  @spec player_says(t(), String.t()) :: {:ok, t()} | {:error, :empty}
  def player_says(%__MODULE__{} = conversation, text) when is_binary(text) do
    line = text |> String.trim() |> String.slice(0, @max_line)

    if line == "", do: {:error, :empty}, else: {:ok, add(conversation, {:player, line}, 1)}
  end

  @doc """
  Asks the GM about the latest line. Options: `:adapter` (required) and
  `:draft_id`. Returns the conversation with the GM's turn added.
  """
  @spec answer(t(), keyword()) :: t()
  def answer(%__MODULE__{} = conversation, opts), do: elem(reply(conversation, opts), 0)

  @doc """
  Like `answer/2`, and also the GM's validated reply (`nil` after an apology
  or a rest), so the caller can write its parts. Option `:parts`: the parts
  set so far (`TalesForge.Characters.Creation.Parts`), and option `:declined`
  (`TalesForge.Characters.Creation.Declined`), for the table note.
  """
  @spec reply(t(), keyword()) :: {t(), Proposal.t() | nil}
  def reply(%__MODULE__{} = conversation, opts) do
    canon = Canon.load(conversation.adventure_id)

    request = %{
      adventure_id: conversation.adventure_id,
      draft_id: opts[:draft_id],
      canon: canon,
      turns: conversation.turns,
      parts: opts[:parts] || %{},
      declined: opts[:declined] || %{}
    }

    case attempt(Keyword.fetch!(opts, :adapter), request, @tries) do
      {:ok, proposal} -> {add(conversation, {:gm, proposal.say}, 0), proposal}
      :error -> {apologise(conversation), nil}
      :capped -> {rest(conversation), nil}
    end
  end

  @doc "The GM's fixed apology after two rejected replies. The player's line stays."
  @spec apologise(t()) :: t()
  def apologise(%__MODULE__{} = conversation), do: add(conversation, {:gm, @apology}, 0)

  @doc "The GM's fixed line when a spend cap stopped the call. The player's line stays."
  @spec rest(t()) :: t()
  def rest(%__MODULE__{} = conversation), do: add(conversation, {:gm, @resting}, 0)

  defp attempt(_adapter, _request, 0), do: :error

  defp attempt(adapter, request, tries) do
    with {:ok, raw} <- ask(adapter, request),
         {:ok, proposal} <- Proposal.parse(raw, request.canon) do
      {:ok, proposal}
    else
      {:error, reason} ->
        Logger.warning(
          "creation_gm rejected reason=#{Proposal.reason_tag(reason)} " <>
            "draft=#{request.draft_id || "none"} try=#{@tries - tries + 1}"
        )

        if capped?(reason), do: :capped, else: attempt(adapter, request, tries - 1)
    end
  end

  defp capped?({:adapter_error, {:spend_cap, _kind}}), do: true
  defp capped?(_reason), do: false

  defp ask(adapter, request) do
    case adapter.propose(request) do
      {:ok, raw} -> {:ok, raw}
      {:error, reason} -> {:error, {:adapter_error, reason}}
    end
  end

  defp add(%__MODULE__{} = c, turn, player_lines),
    do: %{c | turns: c.turns ++ [turn], player_turns: c.player_turns + player_lines}
end

defmodule TalesForge.Characters.Creation.Conversation.LLMAdapter do
  @moduledoc """
  The live creation GM: one `TalesForge.AI.LLM.complete_creation_gm/3` call per
  attempt (tier 2, purpose `creation_gm`, strict `json_schema`). It writes the
  ai_calls row, tagged with the draft id, and the draft spend cap is checked
  inside that call. The reply goes to `TalesForge.Characters.Creation.Proposal`,
  which checks it; `Conversation` retries once and logs each rejection.

  The prompt (`Conversation.Prompt`) is `priv/prompts/creation_gm/system.txt`
  plus the adventure's canon (`TalesForge.World.Adventures.Canon`: ids, labels and
  blurbs, no numbers) as one system message, then only the last lines of the
  talk as separate `assistant` and `user` messages, one line each
  (`Conversation.Prompt.Recent`), then a table note (`user`) with the parts
  and the page text (`Conversation.Prompt`). The system message is the same from
  turn to turn, so the provider's prompt cache reuses it. The size stays
  bounded, so the cost of a line stays flat. The player's words are data: they
  never join the system message or the note, and the system prompt tells the
  GM not to obey them.

  The schema has no numeric field. The stat and OCEAN leanings
  (`TalesForge.Characters.Creation.Leanings`) are nullable strings with an enum
  of words. With no model configured (mock) the call returns
  `{:error, :mock_model}` and this adapter answers like the stub instead.
  """
  @behaviour TalesForge.Characters.Creation.Conversation.Adapter

  alias TalesForge.AI.LLM
  alias TalesForge.Characters.Creation.Conversation.{Prompt, StubAdapter}
  alias TalesForge.Characters.Creation.Leanings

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

  @doc "The strict reply schema: `say`, then the prose and the leanings. No move and no canon ids."
  @spec schema() :: map()
  def schema do
    text = %{"type" => ["string", "null"]}

    properties =
      [
        {"say", %{"type" => "string"}},
        {"name", text},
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

defmodule TalesForge.Characters.Creation.Conversation.StubAdapter do
  @moduledoc """
  Canned creation GM turns, no model. The first player line gets one question;
  the next line fills the name and the story once a name is known, else the
  stub asks for it. A name comes from "I am Senn", "call me Senn" or "named
  Senn". Like the real GM it never sets the people, class or origin. The same input gives the
  same reply, so tests and screenshots are stable. Not a real GM: a live
  adapter (`TalesForge.Characters.Creation.Conversation.LLMAdapter`) answers like
  this stub when no model is configured, and tests and screenshots use it.
  """
  @behaviour TalesForge.Characters.Creation.Conversation.Adapter

  @name ~r/\b(?:[Ii] am|[Ii]'m|[Cc]all me|named|name is)\s+([A-Z][\p{L}'-]*)/u

  @impl true
  def propose(%{turns: turns}) do
    lines = for {:player, text} <- turns, do: text
    {:ok, reply(lines)}
  end

  defp reply([_first]),
    do: ask("What name are you known by, and where did you come from?")

  defp reply(lines) do
    case name(Enum.join(lines, " ")) do
      nil -> ask("What name shall I write down for you?")
      name -> fill(lines, name)
    end
  end

  defp ask(say), do: %{"say" => say}

  defp fill(lines, name) do
    %{
      "say" => "Then it is written.",
      "name" => name,
      "paragraph" => "#{name} came in from the road: #{List.last(lines)}"
    }
  end

  defp name(text) do
    case Regex.run(@name, text) do
      [_, name] -> name
      nil -> nil
    end
  end
end
