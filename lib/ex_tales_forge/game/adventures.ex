defmodule TalesForge.Game.Adventures do
  @moduledoc """
  The adventures a player can start, read from the packs under
  `priv/adventures/<id>/`: the one list that the home page, the create
  screen and the session name use.

  A pack is listed when its `adventure.md` frontmatter has a `title`, a
  `blurb` and a `home_order` (the home page sorts by it). The pack's
  `name` is the adventure's own name and stays what `TalesForge.Game.Pack`
  reads; `title` is what the player sees. An id that is not listed has no
  files to read, so `dir/1` rejects anything but a plain pack id.
  """

  alias TalesForge.Game.Pack.Frontmatter

  @default_id "crossroads_ledger"
  @id_format ~r/\A[a-z0-9_]+\z/

  defstruct [:id, :title, :blurb, :order]

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          blurb: String.t(),
          order: integer()
        }

  # Resolved at runtime (not a module attribute): in a release priv is not at its build path.
  @doc "The directory of all packs."
  @spec root() :: String.t()
  def root, do: Path.join(:code.priv_dir(:ex_tales_forge), "adventures")

  @doc "Whether `term` is shaped like a pack id: lower-case letters, digits and underscores."
  @spec id?(term()) :: boolean()
  def id?(term), do: is_binary(term) and Regex.match?(@id_format, term)

  @doc """
  The directory of one pack. Raises `ArgumentError` for an id that is not
  `id?/1`, so a request parameter cannot leave the packs directory.
  """
  @spec dir(String.t()) :: String.t()
  def dir(adventure_id) do
    if id?(adventure_id),
      do: Path.join(root(), adventure_id),
      else: raise(ArgumentError, "not an adventure id: #{inspect(adventure_id)}")
  end

  @doc "The id of the adventure used when a session names none."
  @spec default_id() :: String.t()
  def default_id, do: @default_id

  @doc "The listed adventures, in `home_order`."
  @spec list() :: [t()]
  def list do
    root()
    |> File.ls!()
    |> Enum.flat_map(&read/1)
    |> Enum.sort_by(&{&1.order, &1.id})
  end

  @doc "The listed adventure with this id."
  @spec fetch(term()) :: {:ok, t()} | :error
  def fetch(adventure_id) do
    case Enum.find(list(), &(&1.id == adventure_id)) do
      nil -> :error
      adventure -> {:ok, adventure}
    end
  end

  @doc "The listed adventure with this id, or the default adventure for an id that is not listed."
  @spec fetch_or_default(term()) :: t()
  def fetch_or_default(adventure_id) do
    list = list()
    Enum.find(list, &(&1.id == adventure_id)) || Enum.find(list, &(&1.id == @default_id))
  end

  @doc "The title of an adventure; an unlisted id gets the default adventure's title."
  @spec title(term()) :: String.t()
  def title(adventure_id), do: adventure_id |> fetch_or_default() |> Map.fetch!(:title)

  defp read(id) do
    path = Path.join([root(), id, "adventure.md"])

    with true <- File.regular?(path),
         {%{"title" => title, "blurb" => blurb, "home_order" => order}, _body}
         when is_binary(title) and is_binary(blurb) and is_integer(order) <-
           Frontmatter.read!(path) do
      [%__MODULE__{id: id, title: title, blurb: blurb, order: order}]
    else
      _ -> []
    end
  end
end
