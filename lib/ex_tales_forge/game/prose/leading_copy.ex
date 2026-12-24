defmodule TalesForge.Game.Prose.LeadingCopy do
  @moduledoc """
  Removes a leading word-for-word copy of this turn's player words from a
  character or GM reply, both on the finished text and while streaming
  (issue #1215).
  """

  @doc "The player's words for `turn` (the spoken words of a `/say`, else `raw_action`)."
  @spec player_words(map() | String.t() | nil) :: String.t() | nil
  def player_words(words) when is_binary(words), do: words

  def player_words(%{prompt: %{context: %{npc_hooks: %{ask: %{words: words}}}}})
      when is_binary(words) and words != "",
      do: words

  def player_words(%{raw_action: raw}) when is_binary(raw), do: raw
  def player_words(_turn), do: nil

  @doc """
  Removes a leading word-for-word copy of `player_words` from `reply`.

  Compares without regard to letter case, straight or curly quote style, or
  extra spaces. A leading copy may also be wrapped in quotes. When nothing
  remains after the copy, or when `player_words` is blank, returns `reply`
  unchanged.
  """
  @spec strip(String.t(), String.t() | nil) :: String.t()
  @spec strip(nil, String.t() | nil) :: nil
  def strip(nil, _player_words), do: nil

  def strip(reply, player_words) when is_binary(reply) do
    case match_leading_copy(reply, normalize_target(player_words)) do
      {:matched, rest} when rest != "" -> rest
      _other -> reply
    end
  end

  @doc """
  Wraps a GM stream callback so each `{:text, prose}` event is cleaned with
  `clean_fn` before streaming. While streamed text is still a prefix of a
  leading copy of `player_words`, the event is held back; once the reply
  differs, streaming continues as usual.
  """
  @spec wrap_stream((term() -> term()), (String.t() -> String.t()), map() | String.t() | nil) ::
          (term() -> term())
  def wrap_stream(on_text, clean_fn, source \\ nil) do
    target = source |> player_words() |> normalize_target()

    fn
      {:text, text} ->
        case stream_text(clean_fn.(text), target) do
          {:emit, cleaned} -> on_text.({:text, cleaned})
          :hold -> :ok
        end

      other ->
        on_text.(other)
    end
  end

  @doc "Cleans the narrative of a `{:ok, gm_result}` reply."
  @spec clean_gm_result(
          term(),
          (String.t() | nil -> String.t() | nil),
          map() | String.t() | nil
        ) :: term()
  def clean_gm_result({:ok, %{narrative: narrative} = gm_result}, clean_fn, source) do
    cleaned = narrative |> clean_fn.() |> strip(player_words(source))
    {:ok, %{gm_result | narrative: cleaned}}
  end

  def clean_gm_result(other, _clean_fn, _player_words), do: other

  defp stream_text(cleaned, []), do: {:emit, cleaned}

  defp stream_text(cleaned, target) when is_binary(cleaned) do
    case match_leading_copy(cleaned, target) do
      {:matched, rest} when rest != "" -> {:emit, rest}
      {:matched, ""} -> :hold
      :prefix -> :hold
      :mismatch -> {:emit, cleaned}
    end
  end

  defp match_leading_copy(_reply, []), do: :mismatch

  defp match_leading_copy(reply, target) when is_binary(reply) do
    case String.trim_leading(reply) do
      "" ->
        :prefix

      trimmed ->
        pick_match(match_unwrapped(trimmed, target), match_wrapped(trimmed, target))
    end
  end

  defp pick_match({:matched, rest}, _wrapped) when rest != "", do: {:matched, rest}
  defp pick_match(_unwrapped, {:matched, rest}) when rest != "", do: {:matched, rest}
  defp pick_match({:matched, ""}, _wrapped), do: {:matched, ""}
  defp pick_match(_unwrapped, {:matched, ""}), do: {:matched, ""}
  defp pick_match(:prefix, _wrapped), do: :prefix
  defp pick_match(_unwrapped, :prefix), do: :prefix
  defp pick_match(:mismatch, :mismatch), do: :mismatch

  defp match_unwrapped(text, target) do
    case match_tokens(text, target) do
      {:matched, after_copy} -> match_boundary(after_copy)
      other -> other
    end
  end

  defp match_wrapped(text, target) do
    with {g, rest} <- String.next_grapheme(text),
         quote_kind when is_binary(quote_kind) <- opening_quote(g) do
      match_wrapped_rest(String.trim_leading(rest), target, quote_kind)
    else
      nil -> :mismatch
    end
  end

  defp match_wrapped_rest("", _target, _quote_kind), do: :prefix

  defp match_wrapped_rest(inner, target, quote_kind) do
    case match_tokens(inner, target) do
      {:matched, after_copy} -> match_closing_quote(String.trim_leading(after_copy), quote_kind)
      other -> other
    end
  end

  defp match_closing_quote(rest, quote_kind) do
    case String.next_grapheme(rest) do
      nil ->
        :prefix

      {g, after_quote} ->
        if normalize_quote(g) == quote_kind, do: match_boundary(after_quote), else: :mismatch
    end
  end

  defp match_boundary(after_copy) do
    case String.next_grapheme(after_copy) do
      nil ->
        {:matched, ""}

      {g, _rest} ->
        if whitespace?(g), do: {:matched, String.trim_leading(after_copy)}, else: :mismatch
    end
  end

  defp match_tokens(rest, []), do: {:matched, rest}

  defp match_tokens(rest, [" " | target_rest]) do
    case String.next_grapheme(rest) do
      nil ->
        :prefix

      {g, r_rest} ->
        if whitespace?(g),
          do: match_tokens(String.trim_leading(r_rest), target_rest),
          else: :mismatch
    end
  end

  defp match_tokens(rest, target) do
    case String.next_grapheme(rest) do
      nil ->
        :prefix

      {g, r_rest} ->
        g
        |> normalize_quote()
        |> String.downcase()
        |> String.graphemes()
        |> match_graphemes(target, r_rest)
    end
  end

  defp match_graphemes([], target, r_rest), do: match_tokens(r_rest, target)

  defp match_graphemes([g | g_rest], [g | t_rest], r_rest),
    do: match_graphemes(g_rest, t_rest, r_rest)

  defp match_graphemes(_norm, _target, _r_rest), do: :mismatch

  defp normalize_target(nil), do: []

  defp normalize_target(text) when is_binary(text) do
    case String.trim(text) do
      "" ->
        []

      trimmed ->
        trimmed
        |> normalize_quotes()
        |> String.downcase()
        |> String.replace(~r/\s+/u, " ")
        |> String.graphemes()
    end
  end

  defp normalize_quotes(text) do
    text
    |> String.replace(["\u201C", "\u201D", "\u201E", "\u201F"], "\"")
    |> String.replace(["\u2018", "\u2019", "\u201A", "\u201B"], "'")
  end

  defp normalize_quote(g) when g in ["\u201C", "\u201D", "\u201E", "\u201F"], do: "\""
  defp normalize_quote(g) when g in ["\u2018", "\u2019", "\u201A", "\u201B"], do: "'"
  defp normalize_quote(g), do: g

  defp opening_quote(g) do
    case normalize_quote(g) do
      "\"" -> "\""
      "'" -> "'"
      _other -> nil
    end
  end

  defp whitespace?(g), do: String.trim(g) == ""
end
