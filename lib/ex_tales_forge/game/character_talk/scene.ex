defmodule TalesForge.Game.CharacterTalk.Scene do
  @moduledoc """
  Sets up the scene of a character talk session (#1218) on its chronicle:

    * `:place`: the player, the character and the witnesses are at this place
      (default: the place where the character starts);
    * `:witnesses`: only these people, the player and the character are at the
      place; every other person there goes to no place. Without it, and
      without a place, the people stay where they are;
    * `:items`: these items lie in the scene place, where the character sees
      them (a new `thing` fact names an item that the chronicle does not know
      yet);
    * `:trust`: the character's relationship score toward the player;
    * `:known`: the character knows the player's name;
    * `:player_name` and `:player_sex`: the player's name and sex.
  """

  import Ecto.Query

  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Repo

  @doc "Sets up `scene` for the character `slug`, or says what is unknown."
  @spec setup(Ecto.UUID.t(), String.t(), map()) :: :ok | {:error, String.t()}
  def setup(session_id, slug, scene) do
    people = people(session_id)
    rows = Chronicle.load(session_id)

    with {:ok, character} <- character(people, slug),
         :ok <- known_people(people, scene[:witnesses] || []),
         {:ok, place} <- place(rows, scene[:place], character),
         :ok <- player_sex(scene[:player_sex]) do
      ctx = %{
        session_id: session_id,
        rows: rows,
        people: people,
        character: character,
        player: Cast.player(session_id),
        place: place,
        scene: scene
      }

      facts = move_facts(ctx) ++ item_facts(ctx) ++ knows(ctx)
      _rows = Chronicle.run(session_id, {:seed, facts})
      trust(ctx, slug)
      player_identity(ctx)
      :ok
    end
  end

  defp people(session_id) do
    Repo.all(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id,
        select: %{id: c.id, slug: c.slug, gm?: c.controller == "gm"}
    )
  end

  defp character(people, slug) do
    case Enum.find(people, &(&1.slug == slug and &1.gm?)) do
      nil -> {:error, "unknown character slug #{inspect(slug)}"}
      person -> {:ok, person}
    end
  end

  defp known_people(people, witnesses) do
    slugs = for p <- people, p.gm?, do: p.slug

    case Enum.reject(witnesses, &(&1 in slugs)) do
      [] -> :ok
      unknown -> {:error, "unknown witness slug #{Enum.map_join(unknown, ", ", &inspect/1)}"}
    end
  end

  # The place id of the scene, or `:keep` when no place is given.
  defp place(_rows, nil, _character), do: {:ok, :keep}

  defp place(rows, place, _character) do
    if Enum.any?(Facts.facts(rows, "place"), &(&1["id"] == place)),
      do: {:ok, place},
      else: {:error, "unknown place #{inspect(place)}"}
  end

  defp player_sex(sex) when sex in [nil, "female", "male"], do: :ok
  defp player_sex(sex), do: {:error, "unknown player sex #{inspect(sex)}: use female or male"}

  defp scene_place(%{place: :keep} = ctx), do: Containers.holder(ctx.rows, ctx.character.id)
  defp scene_place(%{place: place}), do: place

  # Without a place and without witnesses, the people stay where they are.
  defp move_facts(%{place: :keep, scene: scene}) when not is_map_key(scene, :witnesses), do: []

  defp move_facts(ctx) do
    place = scene_place(ctx)
    stay = stay(ctx)

    arrivals(stay, place) ++ departures(ctx.rows, stay, place)
  end

  defp stay(ctx) do
    ids = Map.new(ctx.people, &{&1.slug, &1.id})
    witnesses = Enum.map(ctx.scene[:witnesses] || [], &ids[&1])
    Enum.uniq([ctx.player, ctx.character.id | witnesses])
  end

  defp arrivals(stay, place) do
    Enum.map(stay, &%{"fact" => "at", "thing" => &1, "place" => place})
  end

  defp departures(rows, stay, place) do
    for id <- Facts.people(rows),
        id not in stay,
        Containers.holder(rows, id) == place,
        do: %{"fact" => "at", "thing" => id, "place" => nil}
  end

  defp item_facts(ctx) do
    place = scene_place(ctx)
    known = for %{"id" => id} <- Facts.things(ctx.rows), do: id

    Enum.flat_map(ctx.scene[:items] || [], fn item ->
      thing =
        if item in known,
          do: [],
          else: [
            %{
              "fact" => "thing",
              "id" => item,
              "kind" => "item",
              "name" => String.replace(item, "_", " ")
            }
          ]

      thing ++ [%{"fact" => "at", "thing" => item, "place" => place, "quantity" => 1}]
    end)
  end

  defp knows(%{scene: %{known: true}} = ctx),
    do: [%{"fact" => "knows", "who" => ctx.character.id, "person" => ctx.player}]

  defp knows(_ctx), do: []

  defp trust(%{scene: scene} = ctx, slug) do
    if is_number(scene[:trust]) do
      {:ok, _score} = Relationships.put(ctx.session_id, slug, scene[:trust])
    end

    :ok
  end

  defp player_identity(ctx) do
    if ctx.scene[:player_name], do: rename(ctx, ctx.scene[:player_name])
    if ctx.scene[:player_sex], do: sex(ctx, ctx.scene[:player_sex])
    :ok
  end

  # The chronicle keeps a person's name on its `thing` fact. The chronicle is
  # append-only, and the name read takes the first `thing` fact of an id, so
  # the old fact is deleted and booked again with the new name.
  defp rename(ctx, name) do
    player = ctx.player
    Repo.update_all(from(c in GameCharacter, where: c.id == ^player), set: [name: name])

    events =
      Repo.all(
        from e in SessionEvent,
          where: e.game_session_id == ^ctx.session_id and e.kind == "chronicle.fact",
          where: fragment("?->>'fact'", e.payload) == "thing",
          where: fragment("?->>'id'", e.payload) == ^player
      )

    Enum.each(events, fn event ->
      Repo.delete_all(from e in SessionEvent, where: e.id == ^event.id)
      _rows = Chronicle.run(ctx.session_id, {:seed, [Map.put(event.payload, "name", name)]})
    end)
  end

  # The sex is on the character's definition and in its stored sheet.
  defp sex(ctx, sex) do
    character = Repo.get!(GameCharacter, ctx.player)
    runtime = character.runtime || %{}
    sheet = runtime["sheet"] || %{"extra" => %{}, "missing" => []}
    extra = Map.put(sheet["extra"] || %{}, "sex", sex)

    character
    |> Ecto.Changeset.change(
      definition: Map.put(character.definition || %{}, "sex", sex),
      runtime: Map.put(runtime, "sheet", Map.put(sheet, "extra", extra))
    )
    |> Repo.update!()

    :ok
  end
end
