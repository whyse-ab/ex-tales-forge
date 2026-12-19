defmodule TalesForge.WorldTest do
  @moduledoc """
  The World area: money words, the GM schema, and the stored `world_fact`
  rows that the canon review reads.
  """
  use TalesForge.DataCase, async: true

  doctest TalesForge.World.Prices

  alias TalesForge.AI.LLM
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions
  alias TalesForge.World

  test "the GM schema has no new_facts and no length limits" do
    refute Map.has_key?(Map.new(LLM.narration_schema()["properties"].values), "new_facts")
    refute inspect(LLM.narration_schema()) =~ ~r/max(Length|Items)/
  end

  test "stored_facts reads the world_fact rows of the session by entity, oldest first" do
    {:ok, session} = Sessions.create_session(%{name: "World", adventure_id: "tin_valley"})

    # inserted_at has second precision, so each row gets its own second.
    for {text, second} <- [{"The inn has a blue door.", 0}, {"The inn smells of stew.", 1}] do
      %SessionEvent{inserted_at: DateTime.add(~U[2026-12-19 10:00:00Z], second)}
      |> SessionEvent.changeset(%{
        game_session_id: session.id,
        kind: "world_fact",
        actor: "world",
        player_aware: false,
        tick: 0,
        turn_number: 1,
        payload: %{"entity_id" => "valley_inn", "fact" => %{"kind" => "fact", "text" => text}}
      })
      |> Repo.insert!()
    end

    assert %{"valley_inn" => [%{"text" => "The inn has a blue door."}, %{"text" => _}]} =
             World.stored_facts(session.id)
  end
end
