defmodule TalesForgeWeb.CreationResume do
  @moduledoc """
  "Continue where you left off": the small link on a new creation page to the
  player's latest unfinished draft (`/new/:adventure/:draft_id`). New character
  never resumes a draft by itself; the player chooses.
  """
  use TalesForgeWeb, :html

  attr :adventure, :string, required: true

  attr :draft_id, :string,
    default: nil,
    doc: "the draft to continue; the link is hidden without one"

  def continue_link(assigns) do
    ~H"""
    <p :if={@draft_id} class="shrink-0 px-3 pt-2 text-sm sm:px-6">
      <.link
        id="creation-continue"
        navigate={~p"/new/#{@adventure}/#{@draft_id}"}
        class="text-[var(--paper-accent)] hover:underline"
      >
        Continue where you left off
      </.link>
    </p>
    """
  end
end
