defmodule TalesForge.CharacterCreation.Proposal do
  @moduledoc """
  One reply of the creation GM (`priv/prompts/creation_gm/`, purpose
  `creation_gm`), checked by Elixir before anything reaches the player.

  The GM sends prose (`say`) and may fill text parts that are still empty,
  never game numbers and never the people, class or origin (the player sets
  those: a line, an edit or a canon chip). There is no move: nothing in a
  reply gates the page. `parse/2` takes the decoded reply (string keys):

      %{"say" => "...",
        "name" => "...",
        "pronouns" => "he/him" | "she/her" | "they/them", "paragraph" => "the tale so far",
        "appearance" => "...", "personality" => "...",
        "str" => "strong" | "weak", ..., "openness" => "higher" | "lower", ...}

  and returns `{:ok, %Proposal{}}` or `{:error, reason}`. It rejects a reply
  with a number anywhere and a key it does not know (a `move` is one). A
  stray `people`, `class` or `origin` is dropped and logged by key name
  only, and the rest of the reply is kept. What a reply
  holds is written as GM parts (`TalesForge.CharacterCreation.Parts`), which
  never replace a part the player set. The stat and OCEAN words
  are `TalesForge.CharacterCreation.Leanings` (an unknown word is refused; more
  than two `strong` or `weak` stats are cut). `TalesForge.CharacterCreation.Derive`
  turns the parts' ids and leanings into stats, skills and OCEAN.
  """

  require Logger

  alias TalesForge.CharacterCreation.Conversation.Prompt.Recent
  alias TalesForge.CharacterCreation.{Cues, Leanings, Pronouns}
  alias TalesForge.Game.WorldCanon

  @keys ~w(say name pronouns paragraph appearance personality) ++ Leanings.keys()
  @stray ~w(people class origin)
  @max_text 1200

  defstruct say: "",
            name: nil,
            pronouns: nil,
            paragraph: nil,
            appearance: nil,
            personality: nil,
            leanings: %{}

  @type reason ::
          :not_a_map
          | :missing_say
          | :bad_text
          | :bad_pronouns
          | :bad_leaning
          | {:numeric_key, String.t()}
          | {:unknown_key, String.t()}

  @type t :: %__MODULE__{
          say: String.t(),
          name: String.t() | nil,
          pronouns: String.t() | nil,
          paragraph: String.t() | nil,
          appearance: String.t() | nil,
          personality: String.t() | nil,
          leanings: Leanings.t()
        }

  @doc "Checks a decoded GM reply against the canon."
  @spec parse(term(), WorldCanon.t()) :: {:ok, t()} | {:error, reason()}
  def parse(raw, %WorldCanon{}) when is_map(raw) do
    raw = drop_stray(raw)

    with :ok <- keys(raw),
         {:ok, proposal} <- start(raw),
         {:ok, proposal} <- texts(proposal, raw),
         {:ok, leanings} <- Leanings.parse(raw) do
      {:ok, %{proposal | leanings: leanings}}
    end
  end

  def parse(_raw, %WorldCanon{}), do: {:error, :not_a_map}

  @doc "A short, log-friendly name for a rejection reason."
  @spec reason_tag(term()) :: String.t()
  def reason_tag({:numeric_key, key}), do: "numeric_key:#{key}"
  def reason_tag({:unknown_key, key}), do: "unknown_key:#{key}"
  def reason_tag({:adapter_error, {:spend_cap, kind}}), do: "spend_cap:#{kind}"
  def reason_tag({:adapter_error, _reason}), do: "adapter_error"
  def reason_tag(reason) when is_atom(reason), do: Atom.to_string(reason)
  def reason_tag(_other), do: "unknown"

  # people, class and origin are no longer in the schema: drop them so a
  # model that still sends them does not cost a retry. Log only the key names.
  defp drop_stray(raw) do
    dropped = for key <- @stray, Map.has_key?(raw, key), do: key

    if dropped != [] do
      Logger.warning("creation_gm dropped keys=#{Enum.join(dropped, ",")}")
    end

    Map.drop(raw, @stray)
  end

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
    with {:ok, say} <- say(raw["say"]), do: {:ok, %__MODULE__{say: say}}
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
         {:ok, pronouns} <- Pronouns.parse(raw["pronouns"]),
         {:ok, paragraph} <- text(raw["paragraph"]),
         {:ok, appearance} <- Cues.parse(raw["appearance"]),
         {:ok, personality} <- Cues.parse(raw["personality"]) do
      {:ok,
       %{
         proposal
         | name: name,
           pronouns: pronouns,
           paragraph: paragraph,
           appearance: appearance,
           personality: personality
       }}
    end
  end

  @doc "A text field of a reply: `nil` when missing or blank, else on one line and cut to #{@max_text}."
  @spec text(term()) :: {:ok, String.t() | nil} | {:error, :bad_text}
  def text(nil), do: {:ok, nil}

  def text(value) when is_binary(value) do
    case value |> Recent.flat() |> String.slice(0, @max_text) do
      "" -> {:ok, nil}
      trimmed -> {:ok, trimmed}
    end
  end

  def text(_value), do: {:error, :bad_text}
end
