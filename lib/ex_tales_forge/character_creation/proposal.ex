defmodule TalesForge.CharacterCreation.Proposal do
  @moduledoc """
  One reply of the creation GM (`priv/prompts/creation_gm/`, purpose
  `creation_gm`), checked by Elixir before anything reaches the player.

  The GM sends canon ids and prose, never game numbers. `parse/2` takes the
  decoded reply (string keys):

      %{"move" => "accept" | "ask" | "refuse", "say" => "...",
        "name" => "...", "people" => id, "class" => id, "origin" => id,
        "line" => "one line of who they are", "paragraph" => "the agreed tale",
        "alternative" => id, "swap" => ["str", "wis"], "lean" => "high" | "low"}

  and returns `{:ok, %Proposal{}}` or `{:error, reason}`. It rejects a reply
  with a number anywhere, a key it does not know, an id that is not in the
  adventure's `TalesForge.Game.WorldCanon`, an `accept` that is not complete
  and a `refuse` without an alternative from the canon. `swap` and `lean` are
  reserved for the sealed page; they are checked here and not used yet.
  `TalesForge.CharacterCreation.Derive` turns the agreed ids into stats,
  skills and OCEAN.
  """

  alias TalesForge.CharacterCreation.{Agreed, Cues}
  alias TalesForge.Game.WorldCanon

  @moves %{"accept" => :accept, "ask" => :ask, "refuse" => :refuse}
  @keys ~w(move say name people class origin line paragraph appearance personality alternative swap lean)
  @stats ~w(str dex con int wis cha)
  @leans %{"high" => :high, "low" => :low}
  @max_text 1200
  @kinds [
    {"people", :peoples, :people_id},
    {"class", :classes, :class_id},
    {"origin", :origins, :origin_id}
  ]

  defstruct move: nil,
            say: "",
            name: nil,
            people_id: nil,
            class_id: nil,
            origin_id: nil,
            line: nil,
            paragraph: nil,
            appearance: nil,
            personality: nil,
            alternative: nil,
            swap: nil,
            lean: nil

  @type reason ::
          :not_a_map
          | :bad_move
          | :missing_say
          | :bad_text
          | :incomplete_accept
          | :refuse_without_alternative
          | :bad_swap
          | :bad_lean
          | {:numeric_key, String.t()}
          | {:unknown_key, String.t()}
          | {:unknown_id, String.t(), term()}

  @type t :: %__MODULE__{
          move: :accept | :ask | :refuse,
          say: String.t(),
          name: String.t() | nil,
          people_id: String.t() | nil,
          class_id: String.t() | nil,
          origin_id: String.t() | nil,
          line: String.t() | nil,
          paragraph: String.t() | nil,
          appearance: String.t() | nil,
          personality: String.t() | nil,
          alternative: String.t() | nil,
          swap: [String.t()] | nil,
          lean: :high | :low | nil
        }

  @doc """
  Checks a decoded GM reply against the canon. `agreed` is what is already
  agreed (`nil` at first): a later `accept` may leave out a field of the core
  that `agreed` already holds.
  """
  @spec parse(term(), WorldCanon.t(), t() | nil) :: {:ok, t()} | {:error, reason()}
  def parse(raw, canon, agreed \\ nil)

  def parse(raw, %WorldCanon{} = canon, agreed) when is_map(raw) do
    with :ok <- keys(raw),
         {:ok, proposal} <- start(raw),
         {:ok, proposal} <- texts(proposal, raw),
         {:ok, proposal} <- ids(proposal, raw, canon),
         {:ok, proposal} <- extras(proposal, raw, canon) do
      check(proposal, agreed)
    end
  end

  def parse(_raw, %WorldCanon{}, _agreed), do: {:error, :not_a_map}

  @doc "A short, log-friendly name for a rejection reason."
  @spec reason_tag(term()) :: String.t()
  def reason_tag({:numeric_key, key}), do: "numeric_key:#{key}"
  def reason_tag({:unknown_key, key}), do: "unknown_key:#{key}"
  def reason_tag({:unknown_id, kind, _id}), do: "unknown_id:#{kind}"
  def reason_tag({:adapter_error, {:spend_cap, kind}}), do: "spend_cap:#{kind}"
  def reason_tag({:adapter_error, _reason}), do: "adapter_error"
  def reason_tag(reason) when is_atom(reason), do: Atom.to_string(reason)
  def reason_tag(_other), do: "unknown"

  # A number anywhere in the reply (the GM must not send numbers), or a key
  # that is not in the schema.
  defp keys(raw) do
    Enum.find_value(raw, :ok, fn {key, value} ->
      cond do
        is_number(value) or (is_list(value) and Enum.any?(value, &is_number/1)) ->
          {:error, {:numeric_key, to_string(key)}}

        key not in @keys ->
          {:error, {:unknown_key, to_string(key)}}

        true ->
          nil
      end
    end)
  end

  defp start(raw) do
    with {:ok, move} <- move(raw["move"]),
         {:ok, say} <- say(raw["say"]) do
      {:ok, %__MODULE__{move: move, say: say}}
    end
  end

  defp move(value) do
    case Map.fetch(@moves, value) do
      {:ok, move} -> {:ok, move}
      :error -> {:error, :bad_move}
    end
  end

  defp say(value) do
    case text(value) do
      {:ok, say} when is_binary(say) -> {:ok, say}
      {:ok, nil} -> {:error, :missing_say}
      error -> error
    end
  end

  defp texts(proposal, raw) do
    with {:ok, name} <- text(raw["name"]),
         {:ok, line} <- text(raw["line"]),
         {:ok, paragraph} <- text(raw["paragraph"]),
         {:ok, appearance} <- Cues.parse(raw["appearance"]),
         {:ok, personality} <- Cues.parse(raw["personality"]) do
      {:ok,
       %{
         proposal
         | name: name,
           line: line,
           paragraph: paragraph,
           appearance: appearance,
           personality: personality
       }}
    end
  end

  defp text(nil), do: {:ok, nil}

  defp text(value) when is_binary(value) do
    case value |> String.trim() |> String.slice(0, @max_text) do
      "" -> {:ok, nil}
      trimmed -> {:ok, trimmed}
    end
  end

  defp text(_value), do: {:error, :bad_text}

  defp ids(proposal, raw, canon) do
    Enum.reduce_while(@kinds, {:ok, proposal}, fn {key, list, field}, {:ok, acc} ->
      case id(raw[key], key, Map.fetch!(canon, list)) do
        {:ok, value} -> {:cont, {:ok, Map.put(acc, field, value)}}
        error -> {:halt, error}
      end
    end)
  end

  defp id(nil, _kind, _entries), do: {:ok, nil}
  defp id("", _kind, _entries), do: {:ok, nil}

  defp id(value, kind, entries) do
    if is_binary(value) and Enum.any?(entries, &(&1.id == value)),
      do: {:ok, value},
      else: {:error, {:unknown_id, kind, value}}
  end

  defp extras(proposal, raw, canon) do
    with {:ok, alternative} <- alternative(raw["alternative"], canon),
         {:ok, swap} <- swap(raw["swap"]),
         {:ok, lean} <- lean(raw["lean"]) do
      {:ok, %{proposal | alternative: alternative, swap: swap, lean: lean}}
    end
  end

  defp alternative(nil, _canon), do: {:ok, nil}

  defp alternative(value, canon) do
    entries = canon.peoples ++ canon.classes ++ canon.origins

    if is_binary(value) and Enum.any?(entries, &(&1.id == value)),
      do: {:ok, value},
      else: {:error, {:unknown_id, "alternative", value}}
  end

  defp swap(nil), do: {:ok, nil}

  defp swap([a, b] = pair) when a in @stats and b in @stats and a != b, do: {:ok, pair}
  defp swap(_other), do: {:error, :bad_swap}

  defp lean(nil), do: {:ok, nil}

  defp lean(value) do
    case Map.fetch(@leans, value) do
      {:ok, lean} -> {:ok, lean}
      :error -> {:error, :bad_lean}
    end
  end

  defp check(%__MODULE__{move: :accept} = p, agreed) do
    if Agreed.complete?(Agreed.merge(agreed, p)),
      do: {:ok, p},
      else: {:error, :incomplete_accept}
  end

  defp check(p, _agreed), do: check(p)

  defp check(%__MODULE__{move: :refuse, alternative: nil}),
    do: {:error, :refuse_without_alternative}

  defp check(%__MODULE__{} = p), do: {:ok, p}
end
