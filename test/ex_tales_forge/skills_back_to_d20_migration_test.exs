defmodule TalesForge.SkillsBackToD20MigrationTest do
  @moduledoc "The saved-data step of issue #991: d100 skill levels go back to d20."
  use TalesForge.DataCase, async: false

  alias TalesForge.Repo

  @migration "priv/repo/migrations/20261216120000_skills_back_to_d20.exs"
  @module TalesForge.Repo.Migrations.SkillsBackToD20

  # Another test or the migrator can load the module first. Load it again only if not loaded.
  setup_all do
    unless Code.ensure_loaded?(@module), do: Code.require_file(@migration)
    %{mod: @module}
  end

  defp run(mod, direction), do: Enum.each(mod.statements(direction), &Repo.query!/1)

  defp world(id) do
    %{rows: [[world]]} =
      Repo.query!("SELECT world_state FROM game_sessions WHERE id = $1", [Ecto.UUID.dump!(id)])

    world
  end

  defp session!(world) do
    id = Ecto.UUID.generate()

    Repo.query!(
      "INSERT INTO game_sessions (id, name, world_state, inserted_at, updated_at) VALUES ($1, 't', $2, now(), now())",
      [Ecto.UUID.dump!(id), world]
    )

    id
  end

  test "divides saved session skills by 5, rounded down, one time, and sets skill_d20", %{
    mod: mod
  } do
    id =
      session!(%{
        "game_system" => "skill_d100",
        "character" => %{"skills" => %{"stealth" => 25, "climbing" => 13, "note" => "x"}}
      })

    run(mod, :up)

    assert world(id)["character"]["skills"] == %{"stealth" => 5, "climbing" => 2, "note" => "x"}
    assert world(id)["game_system"] == "skill_d20"

    run(mod, :up)
    assert world(id)["character"]["skills"]["stealth"] == 5

    run(mod, :down)
    assert world(id)["character"]["skills"]["stealth"] == 25
    assert world(id)["game_system"] == "skill_d100"
    refute Map.has_key?(world(id), "d20_from")
  end

  test "divides characters.skills and definition skills by 5", %{mod: mod} do
    session_id = session!(%{"game_system" => "skill_d100"})

    %{rows: [[char_id]]} =
      Repo.query!(
        """
        INSERT INTO characters (id, game_session_id, slug, name, controller, skills, definition, runtime, maslow_level, inserted_at, updated_at)
        VALUES (gen_random_uuid(), $1, 'pc_t', 'T', 'player', $2, $3, '{}'::jsonb, 'esteem', now(), now())
        RETURNING id
        """,
        [
          Ecto.UUID.dump!(session_id),
          %{"stealth" => 25, "persuasion" => 39},
          %{"skills" => %{"stealth" => 25}}
        ]
      )

    run(mod, :up)

    %{rows: [[skills, definition]]} =
      Repo.query!("SELECT skills, definition FROM characters WHERE id = $1", [char_id])

    assert skills == %{"stealth" => 5, "persuasion" => 7}
    assert definition["skills"] == %{"stealth" => 5}
  end
end
