defmodule TalesForgeWeb.PlayMap do
  @moduledoc """
  The Map tab of the play sheet (#1066, #1068). It draws the read model of
  `TalesForge.World.map_view/2` as a read-only 20×20 CSS grid and does not
  read the grid itself. Entrances show their letter, other characters show
  their number, and each legend kind has a named parchment-atlas tone.
  """
  use TalesForgeWeb, :html

  @arrows %{n: "↑", e: "→", s: "↓", w: "←"}

  # Tones by terrain meaning, for the room, settlement and region legends.
  # A kind that is not here takes the neutral paper tone.
  @tones %{
    "wall" => "timber",
    "house" => "timber",
    "storeroom" => "timber",
    "Valley Inn" => "timber",
    "Market Square" => "ochre",
    "Inn yard" => "ochre",
    "Brask's forge" => "timber",
    "Maude's cottage" => "timber",
    "Tin Valley village" => "timber",
    "Mine workings" => "stone",
    "Cut above the nest" => "stone",
    "West road" => "road",
    "muddy street" => "ochre",
    "road" => "road",
    "valley road" => "road",
    "village edge" => "sage",
    "pine woods" => "olive",
    "tin hills" => "stone",
    "scree" => "stone",
    "hearth brickwork" => "stone",
    "creek" => "slate",
    "open hearth" => "ember",
    "kitchen hearth" => "ember",
    "bar desk" => "walnut",
    "barrels" => "walnut",
    "table" => "walnut",
    "chair" => "walnut",
    "ore cart" => "walnut",
    "main door" => "walnut",
    "kitchen back door" => "walnut",
    "inner door" => "walnut",
    "stairs up" => "walnut",
    "stairs down" => "walnut",
    "floor" => "paper"
  }

  @doc """
  The map read model of `world`. Only the known characters in `present`
  get a name; the others show as strangers.
  """
  @spec map_of(map(), [map()]) :: TalesForge.World.Locations.MapView.t() | nil
  def map_of(world, present) do
    TalesForge.World.map_view(world, for(c <- present, c.known?, into: %{}, do: {c.id, c.name}))
  end

  @doc "The named tone of a legend kind: `paper` for a kind with no tone."
  @spec tone(String.t()) :: String.t()
  def tone(kind), do: Map.get(@tones, kind, "paper")

  attr :map, :any, required: true, doc: "a TalesForge.World.Locations.MapView, or nil"

  @doc "The map of the player character's place, or a short line when the place has no grid."
  @spec map_panel(map()) :: Phoenix.LiveView.Rendered.t()
  def map_panel(%{map: nil} = assigns) do
    ~H"""
    <p id="play-map-empty" class="p-4 text-sm text-[var(--paper-muted)]">
      No map for this place yet.
    </p>
    """
  end

  def map_panel(assigns) do
    %{player: player} = map = assigns.map
    places = Map.new(map.places, &{{&1.x, &1.y}, &1})

    assigns =
      assign(assigns,
        places: places,
        characters: Map.new(map.characters, &{{&1.x, &1.y}, &1}),
        arrow: @arrows[player.facing],
        at: places[{player.x, player.y}]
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
            "play-map-tone-#{tone(cell.kind)}",
            cell.label && "play-map-place"
          ]}
        >
          <.marker
            cell={cell}
            map={@map}
            arrow={@arrow}
            place={@places[{cell.x, cell.y}]}
            character={@characters[{cell.x, cell.y}]}
          />
        </div>
      </div>
      <ul
        id="play-map-legend"
        class="mt-2 grid grid-cols-2 gap-x-3 gap-y-1 text-xs text-[var(--paper-ink)]"
      >
        <li id="play-map-legend-you" class="flex items-center gap-1">
          <span class="play-map-you">{@arrow}</span>
          You<span :if={@at}> (at {@at.letter} {@at.name})</span>
        </li>
        <li :for={place <- @map.places} class="flex items-center gap-1" data-place={place.id}>
          <span class="play-map-letter">{place.letter}</span> {place.name}
        </li>
        <li
          :for={c <- @map.characters}
          class="flex items-center gap-1"
          data-legend-character={c.number}
        >
          <span class="play-map-character">{c.number}</span> {c.name || "Stranger"}
        </li>
        <li :for={entry <- @map.legend} class="flex items-center gap-1" data-legend={entry.kind}>
          <span class={["play-map-swatch", "play-map-tone-#{tone(entry.kind)}"]}></span>
          {entry.kind}
        </li>
      </ul>
    </div>
    """
  end

  attr :cell, :map, required: true
  attr :map, :map, required: true
  attr :arrow, :string, required: true
  attr :place, :map, default: nil
  attr :character, :map, default: nil

  defp marker(%{cell: %{x: x, y: y}, map: %{player: %{x: x, y: y}}} = assigns) do
    ~H"""
    <span id="play-map-you" data-cell={"#{@cell.x},#{@cell.y}"} class="play-map-you">{@arrow}</span>
    <span :if={@place} class="play-map-letter play-map-letter-corner" data-letter>
      {@place.letter}
    </span>
    """
  end

  defp marker(%{place: %{}} = assigns) do
    ~H"""
    <span class="play-map-letter" data-letter>{@place.letter}</span>
    """
  end

  defp marker(%{character: %{}} = assigns) do
    ~H"""
    <span class="play-map-character" data-character>{@character.number}</span>
    """
  end

  defp marker(assigns), do: ~H""
end
