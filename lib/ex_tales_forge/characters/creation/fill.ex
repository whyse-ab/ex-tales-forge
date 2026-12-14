defmodule TalesForge.Characters.Creation.Fill.Adapter do
  @moduledoc """
  The GM behind the fill on Begin (`TalesForge.Characters.Creation.Fill`). The
  default is `TalesForge.Characters.Creation.Fill.LLMAdapter` (purpose
  `creation_fill`); tests use `TalesForge.Characters.Creation.Fill.StubAdapter`.
  Config `:ex_tales_forge, :creation_fill_adapter` picks the module.

  `request` is `TalesForge.Characters.Creation.Fill.request/1`. `opts` has
  `:draft_id` (the stored row, for the ai_calls tag and the spend cap). The
  reply is the decoded map `TalesForge.Characters.Creation.Fill.write/2` reads,
  or an error: the caller keeps the defaults on any error.
  """

  @callback fill(request :: map(), opts :: keyword()) :: {:ok, map()} | {:error, term()}
end

defmodule TalesForge.Characters.Creation.Fill do
  @moduledoc """
  The fill on "Begin the tale" (`TalesForgeWeb.CreationLive.FillOnBegin`): the
  text parts the player left blank, written once by one short GM call, so the
  page shows what the tale will start from before it begins. Pure: this module
  decides what is blank, shapes the request and the schema, and writes a reply
  into a draft. The call and the task around it are the LiveView's
  (`TalesForge.Characters.Creation.Fill.Adapter`).

  * **What is blank** (`blanks/1`): the look, carry and paragraph
    with no part at all, and that the player has not cleared or declined. A
    part with a value, whoever set it, is never sent and never touched. A
    key the player cleared (a blank save) or that has a declined entry is
    left blank: the fill never writes it back. The name, sex, people, calling and past are not filled
    (Begin still needs them; the sex is only the player's, `TalesForge.Characters.Creation.Sex`), and the stats, skills and OCEAN are never the
    GM's here: they stay the Elixir defaults (`TalesForge.Characters.Creation.Derive`).
  * **What is written** (`write/2`): each blank part whose reply is usable, as
    a GM part through `TalesForge.Characters.Creation.Declined.put_all/3`. That
    never replaces a part the player or a tweak set, and drops a value the
    player declined. The page then shows these as "GM's suggestion", and a
    clear or a replace goes the declined way, as for any GM line.
  * **Limits:** 10 seconds (`timeout_ms/0`), no retry, at most 400 output
    tokens (`TalesForge.AI.LLM.complete_creation_fill/3`).
  """

  alias TalesForge.Characters.Creation.Conversation.Prompt.Recent
  alias TalesForge.Characters.Creation.{Cues, Declined, Draft, Parts, Proposal}
  alias TalesForge.Characters.Creation.Fill.Blanks
  alias TalesForge.World.Adventures.Canon

  @keys ~w(look carry paragraph)
  @reply %{
    "look" => "appearance",
    "carry" => "personality",
    "paragraph" => "paragraph"
  }
  @timeout 10_000

  @typedoc "How a fill call failed: the type and, for an HTTP error, its status."
  @type failure :: {atom(), non_neg_integer() | nil}

  @doc "How long the fill call may take, in milliseconds."
  @spec timeout_ms() :: pos_integer()
  def timeout_ms, do: @timeout

  @doc "The part keys the fill may write, in page order."
  @spec keys() :: [String.t()]
  def keys, do: @keys

  @doc """
  The fillable part keys of `draft` that have no part, were not cleared by
  the player and have no declined entry.
  """
  @spec blanks(Draft.t()) :: [String.t()]
  def blanks(%Draft{} = draft), do: Blanks.keys(draft, @keys)

  @doc "True when the tale can begin and there is something to fill."
  @spec needed?(Draft.t()) :: boolean()
  def needed?(%Draft{parts: parts} = draft), do: Parts.ready?(parts) and blanks(draft) != []

  @doc """
  The request the adapter gets: the adventure, its canon, the talk, the
  parts, what the player declined and the `blanks` to fill.
  """
  @spec request(Draft.t()) :: map()
  def request(%Draft{} = draft) do
    %{
      adventure_id: draft.adventure_id,
      canon: Canon.load(draft.adventure_id),
      turns: recent(draft),
      parts: draft.parts,
      declined: draft.declined || %{},
      blanks: blanks(draft)
    }
  end

  defp recent(%Draft{conversation: nil}), do: []
  defp recent(%Draft{conversation: talk}), do: Enum.take(talk.turns, -Recent.count())

  @doc "The strict reply schema for the `blanks`: one required string each."
  @spec schema([String.t()]) :: map()
  def schema(blanks) do
    properties = for key <- blanks, do: {@reply[key], property(key)}

    %{
      "type" => "object",
      "required" => Enum.map(properties, &elem(&1, 0)),
      "properties" => Jason.OrderedObject.new(properties)
    }
  end

  defp property(_key), do: %{"type" => "string"}

  @doc """
  `draft` with the usable values of the decoded `reply` written into its
  blank parts as the GM's, and the keys that were written. Anything else in
  the reply is ignored.

  A reply that fills nothing gives the draft as it was and `[]`.
  """
  @spec write(Draft.t(), term()) :: {Draft.t(), [String.t()]}
  def write(%Draft{} = draft, reply) when is_map(reply) do
    blanks = blanks(draft)
    writes = for key <- blanks, value = read(key, reply[@reply[key]]), do: {key, value, nil}
    turn = if draft.conversation, do: draft.conversation.player_turns, else: 0
    filled = Declined.put_all(draft, writes, {:gm, turn})
    {filled, Enum.filter(blanks, &Map.has_key?(filled.parts, &1))}
  end

  def write(%Draft{} = draft, _reply), do: {draft, []}

  defp read("paragraph", value), do: ok(Proposal.text(value))
  defp read(_cue, value), do: ok(Cues.parse(value))

  defp ok({:ok, value}), do: value
  defp ok(_error), do: nil

  @doc """
  The type of a failed fill call, and the HTTP status when it had one. Never
  the body, the headers or the key.

      iex> TalesForge.Characters.Creation.Fill.failure({:api_error, 503, "the body"})
      {:server_error, 503}
      iex> TalesForge.Characters.Creation.Fill.failure(%{reason: :timeout})
      {:timeout, nil}
      iex> TalesForge.Characters.Creation.Fill.failure({:spend_cap, :day})
      {:spend_cap, nil}
  """
  @spec failure(term()) :: failure()
  def failure({:api_error, status, _body}) when status in [401, 403], do: {:auth, status}
  def failure({:api_error, status, _body}) when status >= 500, do: {:server_error, status}
  def failure({:api_error, status, _body}), do: {:http_error, status}
  def failure({:spend_cap, _kind}), do: {:spend_cap, nil}
  def failure(:timeout), do: {:timeout, nil}
  def failure(%{reason: :timeout}), do: {:timeout, nil}
  def failure(reason) when reason in [:invalid_json, :invalid_reply], do: {:invalid_reply, nil}
  def failure(:missing_api_key), do: {:no_key, nil}
  def failure(:crashed), do: {:crashed, nil}
  def failure(_reason), do: {:error, nil}
end

defmodule TalesForge.Characters.Creation.Fill.Blanks do
  @moduledoc """
  The fillable keys of a draft that the fill on Begin may still write:
  those with no part, that the player has not cleared, and that have no
  declined entry (`TalesForge.Characters.Creation.Fill`).
  """
  alias TalesForge.Characters.Creation.Draft

  @doc "The fillable `keys` of `draft` that are still blank in that sense."
  @spec keys(Draft.t(), [String.t()]) :: [String.t()]
  def keys(%Draft{parts: parts, declined: declined, cleared: cleared}, keys) do
    skip = MapSet.new(Map.keys(parts) ++ Map.keys(declined || %{}) ++ (cleared || []))
    Enum.reject(keys, &MapSet.member?(skip, &1))
  end
end

defmodule TalesForge.Characters.Creation.Fill.LLMAdapter do
  @moduledoc """
  The live fill (`TalesForge.Characters.Creation.Fill.Adapter`): one call of
  `TalesForge.AI.LLM.complete_creation_fill/3`, purpose `creation_fill`, with the
  messages of `TalesForge.Characters.Creation.Fill.Prompt` and the schema of the
  blank parts. The call gives up after `TalesForge.Characters.Creation.Fill.timeout_ms/0`
  and is not retried. With no model configured (mock) it answers like
  `TalesForge.Characters.Creation.Fill.StubAdapter`.
  """
  @behaviour TalesForge.Characters.Creation.Fill.Adapter

  alias TalesForge.AI.LLM
  alias TalesForge.Characters.Creation.Fill
  alias TalesForge.Characters.Creation.Fill.{Prompt, StubAdapter}

  @impl true
  def fill(request, opts) do
    result =
      LLM.complete_creation_fill(Prompt.messages(request), Fill.schema(request.blanks),
        draft_id: opts[:draft_id],
        receive_timeout: Fill.timeout_ms()
      )

    case result do
      {:error, :mock_model} -> StubAdapter.fill(request, opts)
      result -> result
    end
  end
end

defmodule TalesForge.Characters.Creation.Fill.Prompt do
  @moduledoc """
  The text of one fill call (`TalesForge.Characters.Creation.Fill.LLMAdapter`):
  the system message (`priv/prompts/creation_fill/system.txt` and the
  adventure's title), the last lines of the talk
  (`TalesForge.Characters.Creation.Conversation.Prompt.Recent`, one message each,
  so the player's words never join the note) and a table note, last: what is set
  (`TalesForge.Characters.Creation.Conversation.PartsNote`), the page text as
  quoted data (`TalesForge.Characters.Creation.Conversation.PageText`) and the
  parts to write. There are no canon lists: the call writes short text only.
  """

  alias TalesForge.Characters.Creation.Conversation.{PageText, PartsNote}
  alias TalesForge.Characters.Creation.Conversation.Prompt.Recent
  alias TalesForge.World.Adventures

  @doc "The chat messages of one fill call."
  @spec messages(map()) :: [%{role: String.t(), content: String.t()}]
  def messages(%{canon: canon} = request) do
    [%{role: "system", content: system(canon)}] ++
      Recent.messages(request.turns) ++ [%{role: "user", content: note(request)}]
  end

  defp system(canon) do
    path = Path.join([:code.priv_dir(:ex_tales_forge), "prompts", "creation_fill", "system.txt"])
    "#{File.read!(path)}\nThe adventure: #{Adventures.title(canon.adventure_id)}\n"
  end

  defp note(%{parts: parts, blanks: blanks} = request) do
    "Table note (from the game, not the player). " <>
      PartsNote.text(request) <>
      "Write these parts, and only these: #{Enum.join(blanks, ", ")}. " <>
      PageText.quoted(parts)
  end
end

defmodule TalesForge.Characters.Creation.Fill.StubAdapter do
  @moduledoc """
  A fill that writes nothing, no model: the live adapter
  (`TalesForge.Characters.Creation.Fill.LLMAdapter`) answers like this when no
  model is configured, and tests use it unless they script a reply. Begin
  then goes ahead at once with the parts as they are.
  """
  @behaviour TalesForge.Characters.Creation.Fill.Adapter

  @impl true
  def fill(_request, _opts), do: {:ok, %{}}
end
