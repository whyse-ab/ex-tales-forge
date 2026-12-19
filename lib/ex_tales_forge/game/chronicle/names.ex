defmodule TalesForge.Game.Chronicle.Names do
  @moduledoc """
  Issue #1023 (decision 0065): a name is a fact. A character knows the name
  of a person only after a `knows` fact
  (`%{"fact" => "knows", "who" => observer, "person" => subject}`). Until
  then the character sees the appearance. The GM gets a person that the
  character does not know by appearance and a neutral handle such as
  `person_3`. Pure: nothing here writes.

  `shown/3` gives the label for one person. `strangers/2` and `mask/2` give
  the handles for the GM prompt.
  """

  alias TalesForge.Game.Chronicle.Facts

  @typedoc "A person that the viewer does not know by name: the handle, the appearance and the real name."
  @type stranger :: %{String.t() => String.t()}

  @doc "True when `who` knows the name of `person`: a `knows` fact, or `who` is `person`."
  @spec knows?([Facts.row()], String.t() | nil, String.t()) :: boolean()
  def knows?(_rows, person, person), do: true

  def knows?(rows, who, person),
    do: Enum.any?(Facts.facts(rows, "knows"), &(&1["who"] == who and &1["person"] == person))

  @doc "The `\"appearance\"` on the `thing` fact of `id`, or nil."
  @spec appearance([Facts.row()], String.t()) :: String.t() | nil
  def appearance(rows, id) do
    case List.keyfind(Facts.things(rows), id, 0) do
      {_, %{"appearance" => appearance}} -> appearance
      _other -> nil
    end
  end

  @doc "The person `id` as `viewer` sees them: the name when `viewer` knows it, else the appearance, else \"a stranger\"."
  @spec shown([Facts.row()], String.t() | nil, String.t()) :: String.t()
  def shown(rows, viewer, id) do
    if knows?(rows, viewer, id),
      do: Facts.name(rows, id),
      else: appearance(rows, id) || "a stranger"
  end

  @doc """
  The short cue of an appearance: the text up to the first comma, for a
  short label such as the Present panel (#1104). A blank appearance gives
  "a stranger".

      iex> TalesForge.Game.Chronicle.Names.cue("A stout woman behind the bar, rolled sleeves.")
      "A stout woman behind the bar"
      iex> TalesForge.Game.Chronicle.Names.cue(nil)
      "a stranger"
  """
  @spec cue(String.t() | nil) :: String.t()
  def cue(appearance) do
    case appearance |> to_string() |> String.split(",", parts: 2) |> hd() |> String.trim() do
      "" -> "a stranger"
      text -> text
    end
  end

  @doc """
  The other people at the place of `actor`, each as `actor` sees them
  (`shown/3`). A person that `actor` knows gets the role on the `thing` fact
  when there is one: "Brenna Holt, the innkeep" (#1028). A stranger gets the
  appearance only, with no role (#1031).
  """
  @spec people([Facts.row()], String.t()) :: [String.t()]
  def people(rows, actor) do
    Enum.map(Facts.perceived(rows, actor).people, fn id ->
      with_role(
        shown(rows, actor, id),
        knows?(rows, actor, id),
        List.keyfind(Facts.things(rows), id, 0)
      )
    end)
  end

  defp with_role(text, true, {_id, %{"role" => role}}), do: "#{text}, the #{role}"
  defp with_role(text, _known, _thing), do: text

  @doc """
  The people of the chronicle that `viewer` does not know by name, by id:
  a neutral `"handle"` (`person_<n>`, from the order of the people on the
  chronicle), the `"appearance"` and the real `"name"`.
  """
  @spec strangers([Facts.row()], String.t() | nil) :: %{String.t() => stranger()}
  def strangers(rows, viewer) do
    for {id, n} <- Enum.with_index(Facts.people(rows), 1),
        not knows?(rows, viewer, id),
        into: %{} do
      {id,
       %{
         "handle" => "person_#{n}",
         "appearance" => shown(rows, viewer, id),
         "name" => Facts.name(rows, id)
       }}
    end
  end

  @doc """
  The engine lines `lines` with the name of each of `strangers` changed to
  its handle, in any letter case, as a whole word: an id such as
  `brenna_holt_lead` stays. The GM gets the allowed moves this way.
  Nothing reads prose here.

      iex> strangers = %{"b" => %{"handle" => "person_2", "name" => "Brenna Holt"}}
      iex> TalesForge.Game.Chronicle.Names.mask(["/buy Ale from brenna holt", "/ask x about brenna_holt_lead"], strangers)
      ["/buy Ale from person_2", "/ask x about brenna_holt_lead"]
  """
  @spec mask([String.t()], %{String.t() => stranger()}) :: [String.t()]
  def mask(lines, strangers) do
    patterns =
      for {_id, s} <- Enum.sort_by(strangers, fn {_id, s} -> -String.length(s["name"]) end),
          do: {~r/\b#{Regex.escape(s["name"])}\b/iu, s["handle"]}

    for line <- lines,
        do:
          Enum.reduce(patterns, line, fn {pattern, handle}, line ->
            String.replace(line, pattern, handle)
          end)
  end

  @doc "The booking of `knows`: `who` knows the name of `person` from now on. Nothing when `who` knows it already."
  @spec know([Facts.row()], String.t(), String.t()) :: {:ok, [map()], String.t()}
  def know(rows, who, person) do
    if knows?(rows, who, person),
      do: {:ok, [], "The name is known already."},
      else:
        {:ok, [%{"fact" => "knows", "who" => who, "person" => person}],
         "#{Facts.name(rows, who)} knows the name #{Facts.name(rows, person)} now."}
  end
end
