defmodule TalesForgeWeb.CreationMargin do
  @moduledoc """
  The talk beside the creation page (`TalesForgeWeb.CreationLive`): the GM
  column, in the dark room, under the page on a phone and beside it on a
  laptop. The dock under it (the latest GM line, the line to the GM and
  "Begin the tale") is `TalesForgeWeb.CreationFoot`.

  The latest GM turn is marked `data-latest`: on a phone the column leaves it
  out, because the dock shows it.
  """
  use TalesForgeWeb, :html

  attr :turns, :list, required: true

  def margin(assigns) do
    assigns = assign(assigns, :last, latest_index(assigns.turns))

    ~H"""
    <aside id="creation-margin" class="ms-margin" aria-labelledby="creation-margin-title">
      <h2 id="creation-margin-title" class="ms-lbl ms-margin-title">Talk with the GM</h2>
      <div id="creation-story" class="ms-creation-story" phx-hook="StoryScroll">
        <div
          :for={{{role, text}, i} <- Enum.with_index(@turns)}
          data-turn={role}
          data-latest={i == @last}
          class="ms-turn"
        >
          <p class="ms-lbl ms-turn-who">{heading(role)}</p>
          <p class="ms-turn-text whitespace-pre-wrap">{text}</p>
        </div>
      </div>
    </aside>
    """
  end

  defp latest_index(turns),
    do:
      Enum.reduce(Enum.with_index(turns), nil, fn {{who, _}, i}, at ->
        if who == :gm, do: i, else: at
      end)

  defp heading(:gm), do: "Game Master"
  defp heading(:player), do: "You said"
end
