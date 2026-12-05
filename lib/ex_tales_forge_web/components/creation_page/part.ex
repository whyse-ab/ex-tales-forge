defmodule TalesForgeWeb.CreationPage.Part do
  @moduledoc """
  A text part of the creation page (`TalesForgeWeb.CreationPage`): the name,
  the bearing, the look and the story. The value is the control: a tap on it
  (or on the pencil at its end) opens the field in place (`edit_part`). Enter
  or a tap elsewhere saves it (`save_part`). Escape or the cross cancels
  (`cancel_edit`). The `InlineEdit` hook sends these. There is no button row.

  Only a value the GM set has a mark: a quiet "GM's suggestion". The player's
  own words and the player's tweaks have none. The pickers are
  `TalesForgeWeb.CreationPickers`.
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
    assigns = assign(assigns, :open, assigns.editing == assigns.key)

    ~H"""
    <section id={@id} class="ms-part" data-fresh={to_string(fresh?(@part, @turn))} data-by={by(@part)}>
      <h3 class="ms-lbl ms-part-label">{@label}</h3>
      <div
        id={"#{@id}-body"}
        class="ms-part-body"
        phx-hook="InlineEdit"
        data-editing={to_string(@open)}
      >
        <p :if={@struck && @struck != @shown} id={"#{@id}-struck"} class="ms-part-struck">
          <s><span class="sr-only">Was: </span>{@struck}</s>
        </p>
        <button
          type="button"
          id={"#{@id}-edit"}
          class="ms-part-edit"
          phx-click="edit_part"
          phx-value-key={@key}
          aria-describedby={gm?(@part) && "#{@id}-by"}
          disabled={@locked}
          hidden={@open}
        >
          <span id={"#{@id}-value"} class="ms-part-value" data-empty={to_string(is_nil(@shown))}>
            {@shown || "Not yet set"}
          </span>
          <svg class="ms-pencil" viewBox="0 0 16 16" aria-hidden="true">
            <path d="M11.4 1.6a1.5 1.5 0 0 1 2.1 0l.9.9a1.5 1.5 0 0 1 0 2.1L5.3 13.7 1.5 14.5l.8-3.8z" />
          </svg>
          <span class="sr-only">Edit {String.downcase(@label)}</span>
        </button>
        <.form
          :if={@open}
          for={%{}}
          id={"#{@id}-form"}
          class="ms-edit"
          phx-submit="save_part"
          data-initial={@shown || ""}
        >
          <input type="hidden" name="key" value={@key} />
          <div class="ms-edit-field">{render_slot(@edit)}</div>
          <button
            type="button"
            id={"#{@id}-cancel"}
            class="ms-edit-cancel"
            phx-click="cancel_edit"
            aria-label={"Cancel editing #{String.downcase(@label)}"}
            data-edit-cancel
          >
            <span aria-hidden="true">✕</span>
          </button>
        </.form>
        <p :if={gm?(@part)} id={"#{@id}-by"} class="ms-part-by">
          <span aria-hidden="true">✒</span> GM's suggestion
        </p>
        {render_slot(@extra)}
      </div>
    </section>
    """
  end

  @doc "Whether the GM set `part`: the only value that has a mark."
  @spec gm?(map() | nil) :: boolean()
  def gm?(%{set_by: :gm}), do: true
  def gm?(_part), do: false

  defp by(nil), do: nil
  defp by(%{set_by: by}), do: by

  @doc "Whether the last turn (`now`) wrote `part`: the gold wash (`data-fresh`)."
  @spec fresh?(map() | nil, integer()) :: boolean()
  def fresh?(nil, _turn), do: false
  def fresh?(%{turn: turn}, now), do: now > 0 and turn == now
end
