defmodule TalesForgeWeb.CreationPage.Part do
  @moduledoc """
  A text part of the creation page (`TalesForgeWeb.CreationPage`): the name,
  the bearing, the look and the story. It shows the value (or "Not yet set"),
  the value struck through after the player's change, whose words it is, and
  a Change button that opens a form in place (`edit_part`, then
  `save_part`). The pickers are `TalesForgeWeb.CreationPickers`.
  """
  use TalesForgeWeb, :html

  attr :id, :string, required: true
  attr :key, :string, required: true
  attr :label, :string, required: true
  attr :part, :any, default: nil
  attr :shown, :string, default: nil
  attr :struck, :string, default: nil, doc: "the value before the player's change, struck through"
  attr :editing, :string, default: nil
  attr :locked, :boolean, default: false
  attr :turn, :integer, default: 0
  slot :edit, required: true
  slot :extra

  def part(assigns) do
    ~H"""
    <section id={@id} class="ms-part" data-fresh={to_string(fresh?(@part, @turn))} data-by={by(@part)}>
      <h3 class="ms-lbl ms-part-label">{@label}</h3>
      <div class="ms-part-body">
        <p :if={@struck && @struck != @shown} id={"#{@id}-struck"} class="ms-part-struck">
          <s><span class="sr-only">Was: </span>{@struck}</s>
        </p>
        <p id={"#{@id}-value"} class="ms-part-value" data-empty={to_string(is_nil(@shown))}>
          {@shown || "Not yet set"}
        </p>
        <p :if={@part} id={"#{@id}-by"} class="ms-part-by">{provenance(@part, @shown)}</p>
        <.form
          :if={@editing == @key}
          for={%{}}
          id={"#{@id}-form"}
          class="ms-part-form"
          phx-submit="save_part"
        >
          <input type="hidden" name="key" value={@key} />
          {render_slot(@edit)}
          <div class="ms-part-actions">
            <button type="submit" class="ms-part-button" disabled={@locked}>Save</button>
            <button type="button" class="ms-part-button" phx-click="cancel_edit">Cancel</button>
          </div>
        </.form>
        <button
          :if={@editing != @key}
          type="button"
          id={"#{@id}-change"}
          class="ms-part-button"
          phx-click="edit_part"
          phx-value-key={@key}
          disabled={@locked}
        >
          Change
        </button>
        {render_slot(@extra)}
      </div>
    </section>
    """
  end

  @doc ~s(Whose words `part` is, for the value `shown`: "✒ your words" or "❧ GM's suggestion".)
  @spec provenance(map() | nil, String.t() | nil) :: String.t() | nil
  def provenance(nil, _shown), do: nil
  def provenance(%{set_by: :gm}, _shown), do: "❧ GM's suggestion"
  def provenance(%{set_by: :tweak}, _shown), do: "✒ your change"

  def provenance(%{words: words}, shown) when is_binary(words) and is_binary(shown) do
    if String.downcase(words) == String.downcase(shown),
      do: "✒ your words",
      else: "✒ your words · “#{words}”"
  end

  def provenance(_part, _shown), do: "✒ your words"

  defp by(nil), do: nil
  defp by(%{set_by: by}), do: by

  @doc "Whether the last turn (`now`) wrote `part`: the gold wash (`data-fresh`)."
  @spec fresh?(map() | nil, integer()) :: boolean()
  def fresh?(nil, _turn), do: false
  def fresh?(%{turn: turn}, now), do: now > 0 and turn == now
end
