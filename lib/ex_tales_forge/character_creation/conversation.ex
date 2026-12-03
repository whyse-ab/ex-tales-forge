defmodule TalesForge.CharacterCreation.Conversation do
  @moduledoc """
  The creation conversation between the player and the GM
  (docs/ui-suggestions/2026-12-03-character-creation): the transcript, the
  `TalesForge.CharacterCreation.Slip`, and the agreed proposal once the GM
  accepts (`TalesForge.CharacterCreation.Agreed`). Pure data and functions; the
  GM is an
  `TalesForge.CharacterCreation.Conversation.Adapter`.

  * The opening line is fixed and free (no call).
  * The talk is open: once the core is agreed the GM keeps talking while the
    player adds clothing, personality and backstory, and each later `accept`
    is folded into what is agreed. Only the player ends it, with "Begin the
    tale"; the GM never does.
  * The player gets #{24} lines at most, a guard on cost and nothing else.
    `player_says/2` stores a line at once
    (the caller saves the draft before it asks the GM), so a failed or slow
    answer never loses the player's last line.
  * `answer/2` asks the adapter, checks the reply with
    `TalesForge.CharacterCreation.Proposal.parse/2`, and tries once more when
    the reply is rejected. Each rejection is logged with its reason. If both
    tries fail, the GM answers with a fixed apology (`apologise/1`) and the
    slip stays as it was. A spend cap (draft or day) is not retried: the GM
    says it is resting (`rest/1`), and the player's line stays.
  """

  require Logger

  alias TalesForge.CharacterCreation.{Agreed, Proposal}
  alias TalesForge.CharacterCreation.Slip
  alias TalesForge.Game.WorldCanon

  @opening "Here begins a tale. Who will you be?"
  @apology "The thread slipped from my fingers. Say that once more, in your own words?"
  @resting "The Game Master is resting for now. Come back a little later and say that again."
  @max_player_turns 24
  @max_line 500
  @tries 2

  defstruct adventure_id: nil, turns: [], slip: %Slip{}, agreed: nil, player_turns: 0

  @type turn :: {:gm | :player, String.t()}
  @type t :: %__MODULE__{
          adventure_id: String.t(),
          turns: [turn()],
          slip: Slip.t(),
          agreed: Proposal.t() | nil,
          player_turns: non_neg_integer()
        }

  @doc "A new conversation: the fixed opening line."
  @spec new(String.t()) :: t()
  def new(adventure_id) when is_binary(adventure_id),
    do: %__MODULE__{adventure_id: adventure_id, turns: [{:gm, @opening}]}

  @doc "The fixed opening line."
  @spec opening() :: String.t()
  def opening, do: @opening

  @doc "The most lines the player may say (24)."
  @spec max_player_turns() :: pos_integer()
  def max_player_turns, do: @max_player_turns

  @doc """
  True when the player has used all the lines. The GM's agreement does not
  close the talk (the player may go on until "Begin the tale").
  """
  @spec closed?(t()) :: boolean()
  def closed?(%__MODULE__{player_turns: n}), do: n >= @max_player_turns

  @doc "Stores the player's line (trimmed, at most #{@max_line} characters)."
  @spec player_says(t(), String.t()) :: {:ok, t()} | {:error, :empty | :closed}
  def player_says(%__MODULE__{} = conversation, text) when is_binary(text) do
    line = text |> String.trim() |> String.slice(0, @max_line)

    cond do
      closed?(conversation) -> {:error, :closed}
      line == "" -> {:error, :empty}
      true -> {:ok, add(conversation, {:player, line}, 1)}
    end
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
  set so far (`TalesForge.CharacterCreation.Parts`), for the table note.
  """
  @spec reply(t(), keyword()) :: {t(), Proposal.t() | nil}
  def reply(%__MODULE__{} = conversation, opts) do
    canon = WorldCanon.load(conversation.adventure_id)

    request = %{
      adventure_id: conversation.adventure_id,
      draft_id: opts[:draft_id],
      agreed: conversation.agreed,
      canon: canon,
      turns: conversation.turns,
      slip: conversation.slip,
      turns_left: @max_player_turns - conversation.player_turns,
      parts: opts[:parts] || %{}
    }

    case attempt(Keyword.fetch!(opts, :adapter), request, @tries) do
      {:ok, proposal} -> {accept(conversation, proposal, canon), proposal}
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
         {:ok, proposal} <- Proposal.parse(raw, request.canon, request.agreed) do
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

  defp accept(conversation, %Proposal{} = proposal, canon) do
    conversation
    |> add({:gm, proposal.say}, 0)
    |> Map.put(:slip, Slip.update(conversation.slip, proposal, canon))
    |> Map.put(:agreed, Agreed.merge(conversation.agreed, proposal))
  end

  defp add(%__MODULE__{} = c, turn, player_lines),
    do: %{c | turns: c.turns ++ [turn], player_turns: c.player_turns + player_lines}
end
