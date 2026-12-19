defmodule TalesForgeWeb.PlayMap do
  @moduledoc """
  The Map tab of the play sheet (#1066). It draws the read model of
  `TalesForge.World.map_view/2` as a read-only 20×20 CSS grid and does not
  read the grid itself.
  """
  use TalesForgeWeb, :html

  @arrows %{n: "↑", e: "→", s: "↓", w: "←"}
  @tones 6

  @doc """
  The map read model of `world`. Only the names of the known characters in
  `present` show as initials.
  """
  @spec map_of(map(), [map()]) :: TalesForge.World.Locations.MapView.t() | nil
  def map_of(world, present) do
    TalesForge.World.map_view(world, for(c <- present, c.known?, into: %{}, do: {c.id, c.name}))
  end

  attr :map, :any, required: true, doc: "a TalesForge.World.Locations.MapView, or nil"

  @doc "The map of the player character's place, or a short line when the place has no grid."
  @spec map_panel(map()) :: Phoenix.LiveView.Rendered.t()
  def map_panel(%{map: nil} = assigns) do
    ~H"""
    <p id="play-map-empty" class="text-sm text-[var(--paper-muted)]">No map for this place yet.</p>
    """
  end

  def map_panel(assigns) do
    tones =
      assigns.map.legend
      |> Enum.with_index()
      |> Map.new(fn {e, i} -> {e.kind, rem(i, @tones)} end)

    characters = Map.new(assigns.map.characters, &{{&1.x, &1.y}, &1})

    assigns =
      assign(assigns,
        tones: tones,
        characters: characters,
        arrow: @arrows[assigns.map.player.facing]
      )

    ~H"""
    <div id="play-map" data-grid={@map.grid_id} class="mx-auto w-full max-w-[22rem]">
      <div class="play-map-grid grid grid-cols-20 overflow-hidden rounded border border-[var(--paper-rule)]">
        <div
          :for={cell <- @map.cells}
          data-cell={"#{cell.x},#{cell.y}"}
          data-kind={cell.kind}
          title={cell.label || cell.kind}
          class={[
            "play-map-cell aspect-square",
            "play-map-tone-#{@tones[cell.kind]}",
            cell.label && "play-map-place"
          ]}
        >
          <.marker cell={cell} map={@map} arrow={@arrow} character={@characters[{cell.x, cell.y}]} />
        </div>
      </div>
      <ul
        id="play-map-legend"
        class="mt-2 grid grid-cols-2 gap-x-3 gap-y-1 text-xs text-[var(--paper-ink)]"
      >
        <li id="play-map-legend-you" class="flex items-center gap-1">
          <span class="play-map-you">{@arrow}</span> You
        </li>
        <li :for={place <- @map.places} class="flex items-center gap-1" data-place={place.id}>
          <span class="play-map-swatch play-map-place"></span> {place.name}
        </li>
        <li :for={entry <- @map.legend} class="flex items-center gap-1" data-legend={entry.kind}>
          <span class={["play-map-swatch", "play-map-tone-#{@tones[entry.kind]}"]}></span>
          {entry.kind}
        </li>
      </ul>
    </div>
    """
  end

  attr :cell, :map, required: true
  attr :map, :map, required: true
  attr :arrow, :string, required: true
  attr :character, :map, default: nil

  defp marker(%{cell: %{x: x, y: y}, map: %{player: %{x: x, y: y}}} = assigns) do
    ~H"""
    <span id="play-map-you" data-cell={"#{@cell.x},#{@cell.y}"} class="play-map-you">{@arrow}</span>
    """
  end

  defp marker(%{character: %{}} = assigns) do
    ~H"""
    <span class="play-map-character" data-character>{@character.initial}</span>
    """
  end

  defp marker(assigns), do: ~H""
end
