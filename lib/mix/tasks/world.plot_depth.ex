defmodule Mix.Tasks.World.PlotDepth do
  @shortdoc "Prints the plot plot depth of each place in an adventure"
  @moduledoc """
  Prints the plot plot depth of each place in an adventure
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

  @impl Mix.Task
  def run(args) do
    {opts, ids, _} = OptionParser.parse(args, strict: [mermaid: :boolean])
    Mix.Task.run("app.config")
    id = List.first(ids) || @default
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
    rows = Enum.map(places, &row/1)
    summary = PlotDepth.summary(places)

    Enum.join([line(@columns) | Enum.map(rows, &line/1)], "\n") <>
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

  defp mermaid_place(place), do: "  #{place.place}[\"#{place.name} (#{place.band})\"]"

  defp row(place) do
    [
      (place.hops || "-") |> to_string(),
      to_string(place.band),
      to_string(place.agenda),
      to_string(place.pull),
      to_string(place.pushback),
      flags(place),
      "#{place.name} (#{place.place})"
    ]
  end

  defp flags(place) do
    [unreachable: place.unreachable?, dead_end: place.dead_end?, collision: place.collision?]
    |> Enum.filter(&elem(&1, 1))
    |> Enum.map_join(",", &(&1 |> elem(0) |> to_string()))
  end

  defp line(cells) do
    widths = [4, 7, 6, 4, 8, 20]
    {head, [last]} = Enum.split(cells, 6)
    (Enum.zip_with(head, widths, &String.pad_trailing/2) ++ [last]) |> Enum.join(" ")
  end
end
