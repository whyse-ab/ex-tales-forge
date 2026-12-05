defmodule TalesForge.CharacterCreation.Declined do
  @keep 5

  @moduledoc """
  What the player turned down on the creation page, part by part
  (`Draft.declined`): a GM value the player replaced or cleared. The GM
  never writes a declined value again, the table note names them, and a
  canon chip never offers one.

  `put_all/3` is how the talk and the in-place edits write a draft: it
  drops a GM write of a declined value, writes the parts through
  `TalesForge.CharacterCreation.Parts.put_all/3`, and notes each GM value
  a player write replaced or cleared (a GM write that changes its own
  value declines nothing). A player's blank save is also kept on
  `Draft.cleared`, so the fill on Begin does not write that part back.
  The last #{@keep} per part are kept.
  Comparison ignores case, surrounding whitespace and trailing punctuation.
  """

  alias TalesForge.CharacterCreation.Conversation.PageText
  alias TalesForge.CharacterCreation.Declined.Cleared
  alias TalesForge.CharacterCreation.{Draft, Parts}

  @type t :: %{optional(String.t()) => [String.t()]}
  @trim ~r/[\p{P}\p{S}]+$/u

  @doc "`draft` with `writes` put as `stamp` (see the moduledoc)."
  @spec put_all(Draft.t(), [Parts.write()], Parts.stamp()) :: Draft.t()
  def put_all(draft, writes, {by, _turn} = stamp) do
    declined = draft.declined || %{}

    case by do
      :gm ->
        writes = Enum.reject(writes, &declined?(declined, &1))
        %{draft | parts: Parts.put_all(draft.parts, writes, stamp)}

      _player ->
        parts = Parts.put_all(draft.parts, writes, stamp)

        Cleared.note(
          %{draft | parts: parts, declined: note(declined, draft.parts, parts)},
          writes
        )
    end
  end

  @doc """
  `parts` without any GM value that is declined. A GM answer that arrives
  after the player changed the page uses this
  (`TalesForgeWeb.CreationLive.Queue.merge/3`).
  """
  @spec drop_gm(Parts.t(), t() | nil) :: Parts.t()
  def drop_gm(parts, declined) do
    Map.reject(parts, fn {key, part} ->
      match?(%{set_by: :gm}, part) and declined?(declined, {key, part.value, nil})
    end)
  end

  @doc """
  The canon entries a chip may offer for the part `key` of a draft's `parts`
  and `declined`: none when the player (or a tweak) set it, otherwise every
  entry but the one shown and the declined ones.
  """
  @spec options(%{:parts => Parts.t(), :declined => t(), optional(atom()) => any()}, String.t(), [
          map()
        ]) :: [map()]
  def options(%{parts: parts, declined: declined}, key, entries) do
    case parts[key] do
      %{set_by: by} when by in [:player, :tweak] ->
        []

      part ->
        out = [part && part.value | Map.get(declined || %{}, key, [])]
        Enum.reject(entries, fn e -> Enum.any?(out, &same?(&1, e.id)) end)
    end
  end

  @doc "The table note's sentence on the declined values (`Conversation.PartsNote`), or an empty string."
  @spec text(t() | nil) :: String.t()
  def text(declined) when declined in [nil, %{}], do: ""

  def text(declined) do
    values =
      for {key, list} <- Enum.sort(declined),
          value <- Enum.reverse(list),
          do: "#{key} \"#{value |> PageText.safe() |> String.slice(0, 80)}\""

    "Declined by the player (never send these again): #{Enum.join(values, "; ")}. "
  end

  defp declined?(declined, {key, value, _words}),
    do: Enum.any?(Map.get(declined || %{}, key, []), &same?(&1, value))

  defp same?(a, b), do: norm(a) == norm(b) and not is_nil(norm(a))

  defp norm(value) when is_binary(value) do
    value |> String.trim() |> String.downcase() |> String.replace(@trim, "") |> String.trim()
  end

  defp norm(_value), do: nil

  # A GM value that is no longer on the page after a write is declined.
  defp note(declined, before, after_parts) do
    Enum.reduce(before, declined, fn
      {key, %{set_by: :gm, value: value}}, acc when is_binary(value) ->
        if same?(Parts.value(after_parts, key), value),
          do: acc,
          else: Map.update(acc, key, [value], &Enum.take(uniq([value | &1]), @keep))

      _part, acc ->
        acc
    end)
  end

  defp uniq(values), do: Enum.uniq_by(values, &norm/1)
end
