defmodule TalesForge.Game.Prologue do
  @moduledoc """
  The narrator prologue of an adventure: `priv/adventures/<id>/prologue.md`,
  shown before the first conversation of character creation
  (docs/ui-suggestions/2026-12-03-character-creation).

      ---
      player_safe: true
      title: Tin Valley
      ---

      Narrator prose, as Markdown paragraphs.

  `fetch/1` returns the prologue only when `player_safe` is the boolean
  `true`, there is a title and the body is not empty. In every other case
  (no file, a draft marked `false`, a quoted `"true"`, an id that is not a
  pack id) it returns `:none`, and the player goes straight to the GM. It
  never raises, and the text is never generated, so it costs no AI call.
  """

  alias TalesForge.Game.Adventures
  alias TalesForge.Game.Pack.Frontmatter

  @enforce_keys [:adventure_id, :title, :body]
  defstruct [:adventure_id, :title, :body]

  @type t :: %__MODULE__{adventure_id: String.t(), title: String.t(), body: String.t()}

  @doc "The prologue of an adventure, or `:none`."
  @spec fetch(term()) :: {:ok, t()} | :none
  def fetch(adventure_id) do
    if Adventures.id?(adventure_id), do: read(adventure_id), else: :none
  end

  defp read(adventure_id) do
    path = adventure_id |> Adventures.dir() |> Path.join("prologue.md")

    with true <- File.regular?(path),
         {%{"player_safe" => true, "title" => title}, body}
         when is_binary(title) and title != "" and body != "" <- Frontmatter.read!(path) do
      {:ok, %__MODULE__{adventure_id: adventure_id, title: title, body: body}}
    else
      _ -> :none
    end
  end
end
