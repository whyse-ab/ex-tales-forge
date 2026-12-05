defmodule TalesForge.CharacterCreation.Fill do
  @moduledoc """
  The fill on "Begin the tale" (`TalesForgeWeb.CreationLive.FillOnBegin`): the
  text parts the player left blank, written once by one short GM call, so the
  page shows what the tale will start from before it begins. Pure: this module
  decides what is blank, shapes the request and the schema, and writes a reply
  into a draft. The call and the task around it are the LiveView's
  (`TalesForge.CharacterCreation.Fill.Adapter`).

  * **What is blank** (`blanks/1`): the pronouns, look, carry and paragraph
    with no part at all, and that the player has not cleared or declined. A
    part with a value, whoever set it, is never sent and never touched. A
    key the player cleared (a blank save) or that has a declined entry is
    left blank: the fill never writes it back. The name, people, calling and past are not filled
    (Begin still needs them), and the stats, skills and OCEAN are never the
    GM's here: they stay the Elixir defaults (`TalesForge.CharacterCreation.Derive`).
    Pronouns the player wrote in a line were read already
    (`TalesForge.CharacterCreation.Pronouns.read/1`), so only unset ones are asked for.
  * **What is written** (`write/2`): each blank part whose reply is usable, as
    a GM part through `TalesForge.CharacterCreation.Declined.put_all/3`. That
    never replaces a part the player or a tweak set, and drops a value the
    player declined. The page then shows these as "GM's suggestion", and a
    clear or a replace goes the declined way, as for any GM line.
  * **Limits:** 10 seconds (`timeout_ms/0`), no retry, at most 400 output
    tokens (`TalesForge.LLM.complete_creation_fill/3`).
  """

  alias TalesForge.CharacterCreation.Conversation.Prompt.Recent
  alias TalesForge.CharacterCreation.{Cues, Declined, Draft, Parts, Pronouns, Proposal}
  alias TalesForge.CharacterCreation.Fill.Blanks
  alias TalesForge.Game.WorldCanon

  @keys ~w(pronouns look carry paragraph)
  @reply %{
    "pronouns" => "pronouns",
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
      canon: WorldCanon.load(draft.adventure_id),
      turns: recent(draft),
      parts: draft.parts,
      declined: draft.declined || %{},
      blanks: blanks(draft)
    }
  end

  defp recent(%Draft{conversation: nil}), do: []
  defp recent(%Draft{conversation: talk}), do: Enum.take(talk.turns, -Recent.count())

  @doc "The strict reply schema for the `blanks`: one required string each (pronouns: a chip)."
  @spec schema([String.t()]) :: map()
  def schema(blanks) do
    properties = for key <- blanks, do: {@reply[key], property(key)}

    %{
      "type" => "object",
      "required" => Enum.map(properties, &elem(&1, 0)),
      "properties" => Jason.OrderedObject.new(properties)
    }
  end

  defp property("pronouns"), do: %{"type" => "string", "enum" => Pronouns.chips()}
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

  defp read("pronouns", value), do: ok(Pronouns.parse(value))
  defp read("paragraph", value), do: ok(Proposal.text(value))
  defp read(_cue, value), do: ok(Cues.parse(value))

  defp ok({:ok, value}), do: value
  defp ok(_error), do: nil

  @doc """
  The type of a failed fill call, and the HTTP status when it had one. Never
  the body, the headers or the key.

      iex> TalesForge.CharacterCreation.Fill.failure({:api_error, 503, "the body"})
      {:server_error, 503}
      iex> TalesForge.CharacterCreation.Fill.failure(%{reason: :timeout})
      {:timeout, nil}
      iex> TalesForge.CharacterCreation.Fill.failure({:spend_cap, :day})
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
