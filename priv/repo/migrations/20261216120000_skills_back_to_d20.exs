defmodule TalesForge.Repo.Migrations.SkillsBackToD20 do
  @moduledoc """
  Skills go back to the 1d20 scale (issue #991). Every saved skill level on
  the 1d100 scale is divided by 5, rounded down, one time. The game tag
  becomes `"skill_d20"`.

  The step changes:

    * `characters.skills`, and `characters.definition["skills"]` when it
      holds skills;
    * `game_sessions.world_state["character"]["skills"]`, and the tag
      `world_state["game_system"]`.

  Each row keeps the mark `d20_from = "skill_d100"` in
  `characters.runtime` or in `world_state`. A row with the mark is not
  changed again, so the step is idempotent. Every saved skill is on the
  d100 scale before this step, so every row is divided one time. `down` multiplies the marked
  rows by 5 and removes the mark.

  Creation drafts are not changed: they are short-lived, and a character
  made from a draft gets its skills from the creation rules.
  """
  use Ecto.Migration

  @old "skill_d100"
  @new "skill_d20"

  def up, do: Enum.each(statements(:up), &execute/1)

  def down, do: Enum.each(statements(:down), &execute/1)

  @doc "The SQL statements of one direction, in order (the test runs them too)."
  def statements(:up) do
    [
      scale_fn(:up),
      """
      UPDATE characters
      SET skills = CASE WHEN skills IS NULL THEN NULL ELSE tf_scale_skills_d20(skills) END,
        definition = CASE
          WHEN jsonb_typeof(definition->'skills') = 'object'
            THEN jsonb_set(definition, '{skills}', tf_scale_skills_d20(definition->'skills'))
          ELSE definition
        END,
        runtime = coalesce(runtime, '{}'::jsonb) || jsonb_build_object('d20_from', '#{@old}')
      WHERE coalesce(runtime->>'d20_from', '') <> '#{@old}'
      """,
      """
      UPDATE game_sessions
      SET world_state = CASE
        WHEN jsonb_typeof(world_state #> '{character,skills}') = 'object'
          THEN jsonb_set(world_state, '{character,skills}', tf_scale_skills_d20(world_state #> '{character,skills}'))
        ELSE world_state
      END || jsonb_build_object('game_system', '#{@new}', 'd20_from', '#{@old}')
      WHERE world_state IS NOT NULL
      AND coalesce(world_state->>'d20_from', '') <> '#{@old}'
      """,
      "DROP FUNCTION tf_scale_skills_d20(jsonb)"
    ]
  end

  def statements(:down) do
    [
      scale_fn(:down),
      """
      UPDATE characters
      SET skills = CASE WHEN skills IS NULL THEN NULL ELSE tf_scale_skills_d20(skills) END,
        definition = CASE
          WHEN jsonb_typeof(definition->'skills') = 'object'
            THEN jsonb_set(definition, '{skills}', tf_scale_skills_d20(definition->'skills'))
          ELSE definition
        END,
        runtime = (runtime - 'd20_from') || jsonb_build_object('game_system', '#{@old}')
      WHERE runtime->>'d20_from' = '#{@old}'
      """,
      """
      UPDATE game_sessions
      SET world_state = (CASE
        WHEN jsonb_typeof(world_state #> '{character,skills}') = 'object'
          THEN jsonb_set(world_state, '{character,skills}', tf_scale_skills_d20(world_state #> '{character,skills}'))
        ELSE world_state
      END || jsonb_build_object('game_system', '#{@old}')) - 'd20_from'
      WHERE world_state->>'d20_from' = '#{@old}'
      """,
      "DROP FUNCTION tf_scale_skills_d20(jsonb)"
    ]
  end

  # Divides (up) or multiplies (down) every numeric value of a skills object
  # by 5. Other values stay as they are.
  defp scale_fn(direction) do
    op =
      if direction == :up,
        do: "floor((value::text)::numeric / 5)",
        else: "(value::text)::numeric * 5"

    """
    CREATE OR REPLACE FUNCTION tf_scale_skills_d20(skills jsonb) RETURNS jsonb AS $$
      SELECT coalesce(
        jsonb_object_agg(
          key,
          CASE WHEN jsonb_typeof(value) = 'number' THEN to_jsonb((#{op})::integer) ELSE value END
        ),
        '{}'::jsonb
      )
      FROM jsonb_each(CASE WHEN jsonb_typeof(skills) = 'object' THEN skills ELSE '{}'::jsonb END)
    $$ LANGUAGE sql IMMUTABLE
    """
  end
end
