defmodule TalesForge.CharacterCreation.Declined do
  @moduledoc """
  What the player turned down on the creation page, part by part
  (`Draft.declined`): a GM value the player replaced or cleared. The GM
  never writes a declined value again, the table note names them, and a
  canon chip never offers one.

  `put_all/3` is how the talk and the in-place edits write parts: it drops a
  GM write of a declined value, writes through
  `TalesForge.CharacterCreation.Parts.put_all/3` (still the only writer), and
  notes each GM value a player write replaced or cleared (a GM write that
  changes its own value declines nothing). The last #{5} per part are kept.
  """

  alias TalesForge.CharacterCreation.Conversation.PageText
  alias TalesForge.CharacterCreation.{Draft, Parts}

  @keep 5

  @type t :: %{optional(String.t()) => [String.t()]}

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
        %{draft | parts: parts, declined: note(declined, draft.parts, parts)}
    end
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
        Enum.reject(entries, &(&1.id in out))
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

  defp declined?(declined, {key, value, _words}), do: value in Map.get(declined, key, [])

  # A GM value that is no longer on the page after a write is declined.
  defp note(declined, before, after_parts) do
    Enum.reduce(before, declined, fn
      {key, %{set_by: :gm, value: value}}, acc when is_binary(value) ->
        if Parts.value(after_parts, key) == value,
          do: acc,
          else: Map.update(acc, key, [value], &Enum.take(Enum.uniq([value | &1]), @keep))

      _part, acc ->
        acc
    end)
  end
end
