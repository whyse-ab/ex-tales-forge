defmodule TalesForgeWeb.CreationMargin do
  @moduledoc """
  The talk beside the creation page (`TalesForgeWeb.CreationLive`): the
  margin with the talk with the GM. The foot under it (the latest GM line, the
  quill and "Begin the tale") is `TalesForgeWeb.CreationFoot`.

  The latest GM turn is marked `data-latest`: on a phone the margin hides it,
  because the foot shows it.
  """
  use TalesForgeWeb, :html

  attr :turns, :list, required: true

  def margin(assigns) do
    assigns = assign(assigns, :last, latest_index(assigns.turns))

    ~H"""
    <aside id="creation-margin" class="play-panel ms-margin" aria-label="Talk with the GM">
      <p class="play-label ms-margin-title">Talk with the GM</p>
      <div id="creation-story" class="ms-creation-story" phx-hook="StoryScroll">
        <div
          :for={{{role, text}, i} <- Enum.with_index(@turns)}
          data-ms-role={role}
          data-latest={i == @last}
          class="space-y-1"
        >
          <p class="play-label">{heading(role)}</p>
          <div><span class="play-narrative-body whitespace-pre-wrap">{text}</span></div>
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
