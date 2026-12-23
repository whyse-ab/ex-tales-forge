defmodule TalesForge.Game.Chronicle.StoryTest do
  use TalesForge.DataCase, async: true

  alias TalesForge.Game.Chronicle.{Command, Story}
  alias TalesForge.Game.Schemas.{SessionEvent, Turn}
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.World.Schemas.Scene

  test "transcript/1 merges scenes, turns and chronicle entries in order with live roles" do
    {:ok, session} = Sessions.create_session(%{name: "Story Reload", adventure_id: "tin_valley"})
    t0 = ~U[2026-12-18 10:00:00Z]

    Repo.delete_all(from s in Scene, where: s.game_session_id == ^session.id)

    Repo.insert!(%Scene{
      game_session_id: session.id,
      location_id: "valley_inn",
      location_name: "Valley Inn",
      narrative: "Lantern light warms the common room.",
      inserted_at: t0
    })

    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: 1,
      player_action: "I step up to the bar.",
      narrative: "Brenna nods from behind the counter.",
      inserted_at: DateTime.add(t0, 10, :second)
    })

    # Chronicle entries between Turn 1 and Turn 2: /look (prose only), /skills (engine + prose),
    # clarifying question (no engine line), refusal (no engine line).
    insert_entry!(session.id, DateTime.add(t0, 20, :second), 1, %{
      "player_text" => "look",
      "engine_line" => nil,
      "prose" => "The hearth glows beside the oak counter.",
      "outcome" => "ok"
    })

    insert_entry!(session.id, DateTime.add(t0, 30, :second), 1, %{
      "player_text" => "/skills",
      "engine_line" => "Your skills: Stealth 4.",
      "prose" => "You weigh what you know best.",
      "outcome" => "ok"
    })

    insert_entry!(session.id, DateTime.add(t0, 40, :second), 1, %{
      "player_text" => "/sell",
      "engine_line" => nil,
      "prose" => "Sell what, friend?",
      "outcome" => "clarify"
    })

    insert_entry!(session.id, DateTime.add(t0, 50, :second), 1, %{
      "player_text" => "/give axe to nobody",
      "engine_line" => nil,
      "prose" => "No one by that name stands here.",
      "outcome" => "refused"
    })

    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: 2,
      player_action: "I ask about the mine.",
      narrative: "Brenna lowers her voice.",
      inserted_at: DateTime.add(t0, 60, :second)
    })

    entries =
      session.id
      |> Sessions.get_session!()
      |> Repo.preload([:turns, :scenes])
      |> Sessions.transcript()

    assert Enum.map(entries, &{&1.role, &1.text}) == [
             {"scene", "Lantern light warms the common room."},
             {"player", "I step up to the bar."},
             {"gm", "Brenna nods from behind the counter."},
             {"player", "look"},
             {"gm", "The hearth glows beside the oak counter."},
             {"player", "/skills"},
             {"engine", "Your skills: Stealth 4."},
             {"gm", "You weigh what you know best."},
             {"player", "/sell"},
             {"gm", "Sell what, friend?"},
             {"player", "/give axe to nobody"},
             {"gm", "No one by that name stands here."},
             {"player", "I ask about the mine."},
             {"gm", "Brenna lowers her voice."}
           ]
  end

  test "transcript/1 keeps chronicle entries between turns even within the same second" do
    {:ok, session} = Sessions.create_session(%{name: "Same Second", adventure_id: "tin_valley"})
    t0 = ~U[2026-12-18 10:00:00Z]

    Repo.delete_all(from s in Scene, where: s.game_session_id == ^session.id)

    Repo.insert!(%Scene{
      game_session_id: session.id,
      location_id: "valley_inn",
      location_name: "Valley Inn",
      narrative: "The room is quiet.",
      inserted_at: t0
    })

    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: 1,
      player_action: "First turn",
      narrative: "First reply",
      inserted_at: t0
    })

    insert_entry!(session.id, t0, 1, %{
      "player_text" => "/skills",
      "engine_line" => "Your skills: Stealth 4.",
      "prose" => "Skills prose.",
      "outcome" => "ok"
    })

    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: 2,
      player_action: "Second turn",
      narrative: "Second reply",
      inserted_at: t0
    })

    entries =
      session.id
      |> Sessions.get_session!()
      |> Repo.preload([:turns, :scenes])
      |> Sessions.transcript()

    assert Enum.map(entries, &{&1.role, &1.text}) == [
             {"scene", "The room is quiet."},
             {"player", "First turn"},
             {"gm", "First reply"},
             {"player", "/skills"},
             {"engine", "Your skills: Stealth 4."},
             {"gm", "Skills prose."},
             {"player", "Second turn"},
             {"gm", "Second reply"}
           ]
  end

  test "record/3 skips speech, /ask and /say, and hides engine line for /look with prose" do
    {:ok, session} = Sessions.create_session(%{name: "Record Filter", adventure_id: "tin_valley"})

    assert %{outcome: :speech} =
             Story.record(%{command: nil, outcome: :speech}, {session.id, "me", []}, "hello")

    assert %{outcome: {:ask, "hello"}} =
             Story.record(
               %{
                 command: %Command{verb: :ask, actor: "me", input: "/ask brenna"},
                 outcome: {:ask, "hello"},
                 prose: nil
               },
               {session.id, "me", []},
               "/ask brenna"
             )

    assert %{outcome: {:said, "You say: hi"}} =
             Story.record(
               %{
                 command: %Command{verb: :say, actor: "me", input: "/say hi"},
                 outcome: {:said, "You say: hi"},
                 prose: nil
               },
               {session.id, "me", []},
               "/say hi"
             )

    assert Story.transcript_rows(session.id) == []

    assert %{outcome: {:ok, "People here: Brenna."}} =
             Story.record(
               %{
                 command: %Command{verb: :look, actor: "me", input: "/look"},
                 outcome: {:ok, "People here: Brenna."},
                 prose: "The inn is warm."
               },
               {session.id, "me", []},
               "/look"
             )

    assert [
             {_key1, %{role: "player", text: "/look"}},
             {_key2, %{role: "gm", text: "The inn is warm."}}
           ] =
             Story.transcript_rows(session.id)
  end

  test "transcript/1 strips Markdown emphasis marks from stored story entries and turns" do
    {:ok, session} =
      Sessions.create_session(%{name: "Old Markdown", adventure_id: "tin_valley"})

    t1 = ~U[2026-06-01 10:00:00Z]
    t2 = ~U[2026-06-01 10:01:00Z]

    insert_entry!(session.id, t1, 0, %{
      "player_text" => "/pick up guild tally slip",
      "engine_line" => nil,
      "prose" => "**Why** does this slip sit here?",
      "outcome" => "ok"
    })

    Repo.insert!(%Turn{
      game_session_id: session.id,
      turn_number: 1,
      player_action: "look around",
      narrative: "She speaks in **bold** and __plain__ words.",
      inserted_at: t2
    })

    session = Repo.preload(session, [:turns, :scenes], force: true)
    gm_texts = for %{role: "gm", text: text} <- Sessions.transcript(session), do: text

    assert "Why does this slip sit here?" in gm_texts
    assert "She speaks in bold and plain words." in gm_texts
    refute Enum.any?(gm_texts, &(&1 =~ "**" or &1 =~ "__"))
  end

  defp insert_entry!(session_id, inserted_at, turn_number, payload) do
    Repo.insert!(%SessionEvent{
      game_session_id: session_id,
      kind: Story.kind(),
      actor: "me",
      player_aware: false,
      tick: 0,
      turn_number: turn_number,
      payload: payload,
      inserted_at: inserted_at
    })
  end
end
