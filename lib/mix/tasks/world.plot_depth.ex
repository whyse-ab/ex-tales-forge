defmodule Mix.Tasks.World.PlotDepth do
  @shortdoc "Prints the plot depth of each place in an adventure"
  @moduledoc """
  Prints the plot depth of each place in an adventure
  (`TalesForge.World.PlotDepth`). Read only; informational.

      mix world.plot_depth
      mix world.plot_depth tin_valley --mermaid

  The adventure id is `tin_valley` when you do not give one. The task loads
  the adventure with the features of a new session.

  Options:

    * `--mermaid` - print a Mermaid graph of the routes, with the band of
      each place, instead of the table.
  """

  use Mix.Task

  alias TalesForge.World
  alias TalesForge.World.PlotDepth

  @default "tin_valley"
  @columns ["hops", "band", "agenda", "pull", "pushback", "flags", "place"]
  @widths [4, 7, 6, 4, 8, 20]

  @impl Mix.Task
  def run(args) do
    {opts, ids, _} = OptionParser.parse(args, strict: [mermaid: :boolean])
    Mix.Task.run("app.config")
    id = List.first(ids, @default)
    known = PlotDepth.adventure_ids()

    if id in known do
      places = id |> World.pack(World.new_session_features()) |> PlotDepth.places()
      Mix.shell().info(if opts[:mermaid], do: mermaid(places), else: table(places))
    else
      Mix.shell().info("No adventure #{id}. Available adventures: #{Enum.join(known, ", ")}")
    end
  end

  @doc "The report table, sorted by hops, then the summary."
  @spec table([PlotDepth.Place.t()]) :: String.t()
  def table(places) do
    summary = PlotDepth.summary(places)
    lines = Enum.map([@columns | Enum.map(places, &row/1)], &line/1)

    Enum.join(lines, "\n") <>
      "\n\nplaces #{summary.places}, unreachable #{summary.unreachable}, " <>
      "dead ends #{summary.dead_ends}, shallow #{summary.shallow}"
  end

  @doc "A Mermaid graph of the routes, each place labelled with its band."
  @spec mermaid([PlotDepth.Place.t()]) :: String.t()
  def mermaid(places) do
    nodes = Enum.map(places, &mermaid_place/1)

    edges =
      for place <- places,
          next <- place.routes,
          place.place < next,
          do: "  #{place.place} --- #{next}"

    Enum.join(["graph LR" | nodes ++ edges], "\n")
  end

  defp mermaid_place(%{enclosing?: true} = place),
    do: ~s|  #{place.place}["#{place.name} (enclosing)"]|

  defp mermaid_place(place), do: ~s|  #{place.place}["#{place.name} (#{place.band})"]|

  defp row(place) do
    [
      to_string(place.hops || "-"),
      band_cell(place),
      to_string(place.agenda),
      to_string(place.pull),
      to_string(place.pushback),
      flags(place),
      "#{place.name} (#{place.place})"
    ]
  end

  defp band_cell(%{enclosing?: true}), do: "-"
  defp band_cell(%{band: band}), do: to_string(band)

  defp flags(place) do
    for {flag, true} <- [
          unreachable: place.unreachable?,
          dead_end: place.dead_end?,
          enclosing: place.enclosing?,
          collision: place.collision?
        ] do
      Atom.to_string(flag)
    end
    |> Enum.join(",")
  end

  defp line(cells) do
    {head, [last]} = Enum.split(cells, 6)
    Enum.join(Enum.zip_with(head, @widths, &String.pad_trailing/2) ++ [last], " ")
  end
end
