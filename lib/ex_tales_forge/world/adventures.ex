defmodule TalesForge.World.Adventures do
  @moduledoc """
  The adventures a player can start, read from the packs under
  `priv/adventures/<id>/`: the one list that the home page, the create
  screen and the session name use.

  A pack is listed when its `adventure.md` frontmatter has a `title`, a
  `blurb` and a `home_order` (the home page sorts by it). The pack's
  `name` is the adventure's own name and stays what `TalesForge.World.Pack`
  reads; `title` is what the player sees. An id that is not listed has no
  files to read, so `dir/1` rejects anything but a plain pack id.
  """

  alias TalesForge.World.Pack.Frontmatter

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

  @doc "The listed adventures, in `home_order`."
  @spec list() :: [t()]
  def list do
    root()
    |> File.ls!()
    |> Enum.flat_map(&read/1)
    |> Enum.sort_by(&{&1.order, &1.id})
  end

  @doc """
  The adventures that the picker offers for a new tale: `list/0` limited to
  the ids in `config :ex_tales_forge, #{inspect(__MODULE__)}, offered: [...]`.
  A pack that is not offered stays in code and data, and a session already in
  it keeps playing: `Pack` and the session read the pack by id.
  """
  @spec offered() :: [t()]
  def offered do
    ids = Application.fetch_env!(:ex_tales_forge, __MODULE__)[:offered]
    Enum.filter(list(), &(&1.id in ids))
  end

  @doc "The offered adventure with this id."
  @spec fetch(term()) :: {:ok, t()} | :error
  def fetch(adventure_id) do
    Enum.find_value(offered(), :error, &(&1.id == adventure_id && {:ok, &1}))
  end

  @doc "The title of a listed adventure. Raises `KeyError` for an id that is not listed."
  @spec title(String.t()) :: String.t()
  def title(adventure_id), do: Map.fetch!(Map.new(list(), &{&1.id, &1.title}), adventure_id)

  defp read(id) do
    path = Path.join([root(), id, "adventure.md"])

    with true <- File.regular?(path),
         {%{"title" => title, "blurb" => blurb, "home_order" => order}, _body} <-
           Frontmatter.read!(path) do
      [%__MODULE__{id: id, title: title, blurb: blurb, order: order}]
    else
      _ -> []
    end
  end
end

defmodule TalesForge.World.Adventures.Prologue do
  @moduledoc """
  The narrator prologue of an adventure: `priv/adventures/<id>/prologue.md`,
  shown before the first conversation of character creation
  (docs/ui-suggestions/2026-12-03-character-creation).

      ---
      player_safe: true
      title: Tin Valley
      ---

      Narrator prose, as Markdown paragraphs.

  `fetch/1` returns the prologue only when `player_safe` is the boolean
  `true`, there is a title and the body is not empty. In every other case
  (no file, a draft marked `false`, a quoted `"true"`, an id that is not a
  pack id) it returns `:none`, and the player goes straight to the GM. It
  never raises, and the text is never generated, so it costs no AI call.
  """

  alias TalesForge.World.Adventures
  alias TalesForge.World.Pack.Frontmatter

  @enforce_keys [:adventure_id, :title, :body]
  defstruct [:adventure_id, :title, :body]

  @type t :: %__MODULE__{adventure_id: String.t(), title: String.t(), body: String.t()}

  @doc "The prologue of an adventure, or `:none`."
  @spec fetch(term()) :: {:ok, t()} | :none
  def fetch(adventure_id) do
    if Adventures.id?(adventure_id), do: read(adventure_id), else: :none
  end

  defp read(adventure_id) do
    path = adventure_id |> Adventures.dir() |> Path.join("prologue.md")

    with true <- File.regular?(path),
         {%{"player_safe" => true, "title" => title}, body}
         when is_binary(title) and title != "" and body != "" <- Frontmatter.read!(path) do
      {:ok, %__MODULE__{adventure_id: adventure_id, title: title, body: body}}
    else
      _ -> :none
    end
  end
end

defmodule TalesForge.World.Adventures.Canon do
  @moduledoc """
  What a player may be in one adventure: the peoples, classes and origins
  (past occupations) its world allows, from `priv/adventures/<id>/canon.json`.

      {"peoples": [{"id": "human", "label": "Human", "blurb": "..."}],
       "classes": [...], "origins": [...]}

  An `id` is a label of the character rules (`TalesForge.Characters.Creation.rules/1`):
  a race, a class, and an origin from the rules' occupation choices. A blurb is
  player-facing, with no game numbers. `load/1` raises `ArgumentError` for a
  missing or malformed file, an unknown or repeated id, or an empty list; the
  test that loads every pack makes that fail in CI, not for a player.
  """

  alias TalesForge.Characters.Creation
  alias TalesForge.World.Adventures
  alias TalesForge.World.Adventures.Canon.Entry

  @kinds ~w(peoples classes origins)

  defstruct adventure_id: nil, peoples: [], classes: [], origins: []

  @type t :: %__MODULE__{
          adventure_id: String.t(),
          peoples: [Entry.t()],
          classes: [Entry.t()],
          origins: [Entry.t()]
        }

  @doc "The canon of an adventure, checked against its character rules."
  @spec load(String.t()) :: t()
  def load(adventure_id) when is_binary(adventure_id) do
    path = adventure_id |> Adventures.dir() |> Path.join("canon.json")

    unless File.regular?(path), do: raise(ArgumentError, "canon.json missing in #{path}")

    raw = path |> File.read!() |> Jason.decode!() |> Map.delete("_doc")
    source = "#{adventure_id} canon.json"

    case Map.keys(raw) -- @kinds do
      [] -> :ok
      extra -> raise ArgumentError, "#{source}: unknown keys #{inspect(extra)}"
    end

    rules = Creation.rules(adventure_id)

    %__MODULE__{
      adventure_id: adventure_id,
      peoples: entries!(raw["peoples"], {"peoples", allowed("peoples", rules)}, source),
      classes: entries!(raw["classes"], {"classes", allowed("classes", rules)}, source),
      origins: entries!(raw["origins"], {"origins", allowed("origins", rules)}, source)
    }
  end

  # The ids the character rules know for each kind of canon entry.
  defp allowed("peoples", %{"labels" => labels}), do: Map.keys(labels["races"])
  defp allowed("classes", %{"labels" => labels}), do: Map.keys(labels["classes"])
  defp allowed("origins", %{"creation" => creation}), do: creation["occupation"]["choices"]

  defp entries!(list, {kind, allowed_ids}, source) when is_list(list) and list != [] do
    entries = Enum.map(list, &Entry.new!(&1, "#{source} #{kind}"))
    ids = Enum.map(entries, & &1.id)

    case {ids -- Enum.uniq(ids), ids -- allowed_ids} do
      {[], []} -> entries
      {[], unknown} -> raise ArgumentError, "#{source}: unknown #{kind} #{inspect(unknown)}"
      {repeated, _} -> raise ArgumentError, "#{source}: repeated #{kind} #{inspect(repeated)}"
    end
  end

  defp entries!(_other, {kind, _allowed_ids}, source),
    do: raise(ArgumentError, "#{source}: #{kind} must be a non-empty list")
end

defmodule TalesForge.World.Adventures.Canon.Entry do
  @moduledoc "One people, class or origin in a `TalesForge.World.Adventures.Canon`."

  @enforce_keys [:id, :label, :blurb]
  defstruct [:id, :label, :blurb]

  @type t :: %__MODULE__{id: String.t(), label: String.t(), blurb: String.t()}

  @doc "Builds an entry from a decoded JSON map; raises `ArgumentError` naming `where`."
  @spec new!(term(), String.t()) :: t()
  def new!(%{"id" => id, "label" => label, "blurb" => blurb}, _where)
      when is_binary(id) and id != "" and is_binary(label) and label != "" and is_binary(blurb),
      do: %__MODULE__{id: id, label: label, blurb: blurb}

  def new!(other, where),
    do:
      raise(ArgumentError, "#{where}: an entry needs id, label and blurb, got #{inspect(other)}")
end

defmodule TalesForge.World.Pack.Frontmatter do
  @moduledoc """
  Reads the Markdown files of an adventure pack: an optional `---` block of
  flat `key: value` lines at the top, then the body.

  The block is not full YAML. It knows scalars (`true`/`false`, integers
  and strings), inline lists (`[a, "b"]`) and block lists (a
  `key:` line followed by `- item` lines). Comments (`#`) and lines it does
  not understand are skipped. It is shared by `TalesForge.World.Pack`,
  `TalesForge.World.Adventures` and `TalesForge.World.Adventures.Prologue`.
  """

  @block ~r/\A\s*---\s*\n(.*?)\n---\s*\n(.*)/s
  @key_value ~r/^([A-Za-z0-9_]+):\s*(.*)$/

  @doc "The frontmatter map (string keys) and the trimmed body of a file."
  @spec read!(Path.t()) :: {map(), String.t()}
  def read!(path), do: path |> File.read!() |> parse()

  @doc "`read!/1` for a string. Without a `---` block the map is empty."
  @spec parse(String.t()) :: {map(), String.t()}
  def parse(content) do
    case Regex.run(@block, content, capture: :all_but_first) do
      [yaml, body] -> {parse_yaml(yaml), String.trim(body)}
      _ -> {%{}, String.trim(content)}
    end
  end

  defp parse_yaml(yaml) do
    yaml
    |> String.split(~r/\r?\n/)
    |> Enum.reduce({%{}, nil}, fn line, {acc, list_key} ->
      parse_line(String.trim(line), acc, list_key)
    end)
    |> elem(0)
  end

  defp parse_line("", acc, list_key), do: {acc, list_key}
  defp parse_line("#" <> _, acc, list_key), do: {acc, list_key}

  defp parse_line("- " <> rest, acc, list_key) when is_binary(list_key),
    do: {Map.update!(acc, list_key, &(&1 ++ [scalar(rest)])), list_key}

  defp parse_line(trimmed, acc, list_key),
    do: @key_value |> Regex.run(trimmed, capture: :all_but_first) |> put_entry(acc, list_key)

  # `key:` opens a block list; `key: value` sets a scalar and closes any list.
  defp put_entry([key, ""], acc, _list_key), do: {Map.put(acc, key, []), key}
  defp put_entry([key, value], acc, _list_key), do: {Map.put(acc, key, scalar(value)), nil}
  defp put_entry(nil, acc, list_key), do: {acc, list_key}

  defp scalar(val) do
    cond do
      String.match?(val, ~r/^\[.*\]$/) -> inline_list(val)
      String.match?(val, ~r/^true$/i) -> true
      String.match?(val, ~r/^false$/i) -> false
      String.match?(val, ~r/^-?\d+$/) -> String.to_integer(val)
      true -> String.trim(val, "\"'")
    end
  end

  # `[a, "b"]` as a list of strings.
  defp inline_list(val) do
    val
    |> String.trim_leading("[")
    |> String.trim_trailing("]")
    |> String.split(~r/\s*,\s*/)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&String.trim(&1, "\"'"))
  end
end
