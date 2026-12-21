defmodule TalesForge.World.Adventures.Prologue do
  @moduledoc """
  The narrator prologue of an adventure: `priv/adventures/<id>/prologue.md`,
  shown before the first conversation of character creation
  (docs/ui-suggestions/2026-12-03-character-creation).

      ---
      player_safe: true
      title: Tin Valley
      plates:
        - 1: drovers_rest
      ---

      Narrator prose, as Markdown paragraphs.

  `fetch/1` returns the prologue only when `player_safe` is the boolean
  `true`, there is a title and the body is not empty. In every other case
  (no file, a draft marked `false`, a quoted `"true"`, an id that is not a
  pack id) it returns `:none`, and the player goes straight to the GM. It
  never raises, and the text is never generated, so it costs no AI call.

  The optional `plates` frontmatter maps 1-based starting beat numbers to
  plate slugs resolved via `TalesForge.Visuals.prologue_plate_url/2`
  (decision 0094). Entries whose image file is absent are dropped.
  """

  alias TalesForge.Visuals
  alias TalesForge.World.Adventures
  alias TalesForge.World.Pack.Frontmatter

  @plate_entry ~r/\A([1-9]\d*)\s*:\s*([a-zA-Z0-9_-]+)\z/

  @enforce_keys [:adventure_id, :title, :body]
  defstruct [:adventure_id, :title, :body, plates: []]

  @type plate :: %{beat: pos_integer(), slug: String.t(), url: String.t()}
  @type t :: %__MODULE__{
          adventure_id: String.t(),
          title: String.t(),
          body: String.t(),
          plates: [plate()]
        }

  @doc "The prologue of an adventure, or `:none`."
  @spec fetch(term()) :: {:ok, t()} | :none
  def fetch(adventure_id) do
    if Adventures.id?(adventure_id), do: read(adventure_id), else: :none
  end

  defp read(adventure_id) do
    path = adventure_id |> Adventures.dir() |> Path.join("prologue.md")

    with true <- File.regular?(path),
         {%{"player_safe" => true, "title" => title} = fm, body}
         when is_binary(title) and title != "" and body != "" <- Frontmatter.read!(path) do
      {:ok,
       %__MODULE__{
         adventure_id: adventure_id,
         title: title,
         body: body,
         plates: resolve_plates(adventure_id, Map.get(fm, "plates"))
       }}
    else
      _ -> :none
    end
  end

  defp resolve_plates(adventure_id, entries) when is_list(entries) do
    entries
    |> Enum.flat_map(&parse_plate(adventure_id, &1))
    |> Enum.sort_by(& &1.beat)
    |> Enum.uniq_by(& &1.beat)
  end

  defp resolve_plates(_adventure_id, _other), do: []

  defp parse_plate(adventure_id, entry) when is_binary(entry) do
    with [beat_str, slug] <- Regex.run(@plate_entry, String.trim(entry), capture: :all_but_first),
         url when is_binary(url) <- Visuals.prologue_plate_url(adventure_id, slug) do
      [%{beat: String.to_integer(beat_str), slug: slug, url: url}]
    else
      _ -> []
    end
  end

  defp parse_plate(_adventure_id, _entry), do: []
end
