defmodule TalesForge.World.Worlds do
  @moduledoc """
  The playable and upcoming worlds shown on the Choose a World shelf and each
  world's frontispiece, loaded at runtime from `priv/worlds/*.json`.

  All world prose, tags, subtitles, blurbs, pills, cover references and
  placeholder text live in the JSON files so adding a world is pure data.
  """

  @id_format ~r/\A[a-z0-9_]+\z/

  @string_fields [
    :eyebrow,
    :intro,
    :how_it_plays_label,
    :how_it_plays,
    :tales_heading,
    :cta_label,
    :placeholder_title,
    :placeholder_body
  ]

  @nullable_fields [:cover_image, :banner_image, :cover_art, :badge_label, :coming_soon_label]

  defstruct [
    :id,
    :name,
    :order,
    :status,
    :tag,
    :eyebrow,
    :subtitle,
    :blurb,
    :intro,
    :pills,
    :how_it_plays_label,
    :how_it_plays,
    :cover_image,
    :banner_image,
    :cover_art,
    :badge_label,
    :coming_soon_label,
    :tales_heading,
    :cta_label,
    :placeholder_title,
    :placeholder_body
  ]

  @type status :: :playable | :coming_soon

  @type t :: %__MODULE__{
          id: String.t(),
          name: String.t(),
          order: integer(),
          status: status(),
          tag: String.t(),
          eyebrow: String.t(),
          subtitle: String.t(),
          blurb: String.t(),
          intro: String.t(),
          pills: [String.t()],
          how_it_plays_label: String.t(),
          how_it_plays: String.t(),
          cover_image: String.t() | nil,
          banner_image: String.t() | nil,
          cover_art: String.t() | nil,
          badge_label: String.t() | nil,
          coming_soon_label: String.t() | nil,
          tales_heading: String.t(),
          cta_label: String.t(),
          placeholder_title: String.t(),
          placeholder_body: String.t()
        }

  # Resolved at runtime (not a module attribute): in a release priv is not at its build path.
  @doc "The directory of world JSON files."
  @spec root() :: String.t()
  def root, do: Path.join(:code.priv_dir(:ex_tales_forge), "worlds")

  @doc "Whether `term` is shaped like a world id: lower-case letters, digits and underscores."
  @spec id?(term()) :: boolean()
  def id?(term), do: is_binary(term) and Regex.match?(@id_format, term)

  @doc "All worlds from `priv/worlds/*.json`, sorted by `order` then `id`."
  @spec list() :: [t()]
  def list do
    root()
    |> File.ls!()
    |> Enum.filter(&String.ends_with?(&1, ".json"))
    |> Enum.map(&read!/1)
    |> Enum.sort_by(&{&1.order, &1.id})
  end

  @doc "Fetches the world with `world_id`, or `:error` for an invalid or unknown id."
  @spec fetch(term()) :: {:ok, t()} | :error
  def fetch(world_id) do
    if id?(world_id) do
      Enum.find_value(list(), :error, &(&1.id == world_id && {:ok, &1}))
    else
      :error
    end
  end

  defp read!(filename) do
    root()
    |> Path.join(filename)
    |> File.read!()
    |> Jason.decode!()
    |> build!(filename)
  end

  defp build!(%{"id" => id, "name" => name, "order" => order, "status" => status} = raw, file)
       when is_binary(id) and is_binary(name) and is_integer(order) do
    unless id?(id), do: raise(ArgumentError, "#{file}: invalid world id #{inspect(id)}")

    fields =
      %{
        id: id,
        name: name,
        order: order,
        status: parse_status!(status, file),
        tag: Map.fetch!(raw, "tag"),
        subtitle: Map.fetch!(raw, "subtitle"),
        blurb: Map.fetch!(raw, "blurb"),
        pills: Map.get(raw, "pills", [])
      }
      |> put_optional(raw, {@string_fields, ""})
      |> put_optional(raw, {@nullable_fields, nil})

    struct!(__MODULE__, fields)
  end

  defp build!(other, file),
    do: raise(ArgumentError, "#{file}: malformed world entry #{inspect(other)}")

  defp put_optional(acc, raw, {keys, default}) do
    Enum.reduce(keys, acc, fn key, map ->
      Map.put(map, key, Map.get(raw, Atom.to_string(key), default))
    end)
  end

  defp parse_status!("playable", _file), do: :playable
  defp parse_status!("coming_soon", _file), do: :coming_soon

  defp parse_status!(other, file),
    do: raise(ArgumentError, "#{file}: unknown world status #{inspect(other)}")
end
