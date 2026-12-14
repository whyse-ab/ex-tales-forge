defmodule TalesForge.Characters.Creation.Declined do
  @keep 5

  @moduledoc """
  What the player turned down on the creation page, part by part
  (`Draft.declined`): a GM value the player replaced or cleared. The GM
  never writes a declined value again, and the table note names them.

  `put_all/3` is how the talk and the in-place edits write a draft: it
  drops a GM write of a declined value, writes the parts through
  `TalesForge.Characters.Creation.Parts.put_all/3`, and notes each GM value
  a player write replaced or cleared (a GM write that changes its own
  value declines nothing). A player's blank save is also kept on
  `Draft.cleared`, so the fill on Begin does not write that part back.
  The last #{@keep} per part are kept.
  Comparison ignores case, surrounding whitespace and trailing punctuation.
  """

  alias TalesForge.Characters.Creation.Conversation.PageText
  alias TalesForge.Characters.Creation.Declined.Cleared
  alias TalesForge.Characters.Creation.{Draft, Parts}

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

defmodule TalesForge.Characters.Creation.Declined.Cleared do
  @moduledoc """
  The parts a player deliberately cleared (a blank save), kept on
  `Draft.cleared` so the fill on Begin does not write them back
  (`TalesForge.Characters.Creation.Fill`).
  """
  alias TalesForge.Characters.Creation.Draft
  alias TalesForge.Characters.Creation.Parts

  @doc """
  `draft` with any `:clear` in `writes` added to `Draft.cleared`, and any
  key the player writes a value for taken off that list.
  """
  @spec note(Draft.t(), [Parts.write()]) :: Draft.t()
  def note(draft, writes) do
    keys =
      Enum.reduce(writes, draft.cleared || [], fn
        {key, :clear, _}, acc -> Enum.uniq(acc ++ [key])
        {key, value, _}, acc when is_binary(value) -> List.delete(acc, key)
        _write, acc -> acc
      end)

    %{draft | cleared: keys}
  end
end
