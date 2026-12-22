defmodule TalesForgeWeb.CreationResume do
  @moduledoc """
  "Continue where you left off": the small link on a new creation page to the
  player's latest unfinished draft (`/new/:adventure/:draft_id`). New character
  never resumes a draft by itself; the player chooses. It sits in the page
  header (the prologue header or the creation bar) as a quiet outlined button,
  at least 44px tall (`.ms-creation-continue`).
  """
  use TalesForgeWeb, :html

  attr :adventure, :string, required: true

  attr :draft_id, :string,
    default: nil,
    doc: "the draft to continue; the link is hidden without one"

  def continue_link(assigns) do
    ~H"""
    <.link
      :if={@draft_id}
      id="creation-continue"
      navigate={~p"/new/#{@adventure}/#{@draft_id}"}
      class="play-label ms-creation-continue"
    >
      Continue where you left off
    </.link>
    """
  end
end
