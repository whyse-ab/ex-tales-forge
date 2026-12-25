defmodule TalesForge.Characters.Cast.FirstMeetingTest do
  use TalesForge.DataCase, async: true
  alias TalesForge.Characters
  alias TalesForge.Characters.People

  alias TalesForge.Characters.Cast.FirstMeeting
  alias TalesForge.Characters.Roster
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  doctest TalesForge.Characters.Cast.FirstMeeting

  @fixture "test/fixtures/first_meeting/ezzor_turn_19.json" |> File.read!() |> Jason.decode!()
  @wil hd(Map.keys(@fixture["expect"]))

  defp npc(memories), do: %{runtime_state: %{"memories" => memories}}

  describe "status/3 and mark/3" do
    test "empty memory and a zero score is a first meeting" do
      assert FirstMeeting.status({npc([]), 0.0}, "Ezzor") == :first_meeting
      assert FirstMeeting.status({%{runtime_state: nil}, 0.0}, nil) == :first_meeting
    end

    test "a memory or a relationship score means has met" do
      assert FirstMeeting.status({npc([%{"summary" => "Paid Ezzor."}]), 0.0}, "Ezzor") ==
               :has_met

      assert FirstMeeting.status({npc([]), -0.2}, "Ezzor") == :has_met
    end
  end

  # In the real session the NPCs had only "Overheard player: ..." memories
  # (OnOverheard), which do not name Ezzor.
  describe "Ezzor turn 19 (fixture)" do
    setup do
      {:ok, session} = Sessions.create_session(%{adventure_id: @fixture["adventure_id"]})
      # "I walk out to the inn yard." is the move `/go inn yard` (#947).
      me = TalesForge.Game.Chronicle.Cast.player(session.id)
      assert %{outcome: {:ok, _}} = TalesForge.Game.slash_command(session.id, me, "/go inn yard")
      assert {:ok, _} = Sessions.submit_message(session.id, "I look around.")
      {:ok, session: Repo.get!(GameSession, session.id)}
    end

    test "Wil is a first meeting in his NPC Actor sheet; the GM prompt has no meeting data",
         %{session: session} do
      world = session.world_state
      present = Enum.sort(world["present_npcs"])
      assert present == @fixture["present_npcs"]

      marks =
        present
        |> Enum.map(fn slug ->
          inst = People.get(session.id, slug)

          recorded =
            TalesForge.Characters.Memory.Relationships.recorded_score(
              inst.row.id,
              TalesForge.Characters.Memory.Relationships.player_id(session.id)
            ) || 0.0

          {inst, recorded}
        end)
        |> FirstMeeting.mark(@fixture["character"])

      for {id, want} <- @fixture["expect"], do: assert(to_string(marks[id]) == want)

      sheet = Characters.sheet(session.id, @wil, character: @fixture["character"])
      assert sheet =~ ~s("meeting": "first_meeting")

      gm = Roster.format_gm_sections(session.id, present)
      refute gm =~ "meeting"
      refute gm =~ "has never met the character"
    end

    test "after Wil has a memory of Ezzor, he has met him", %{session: session} do
      :ok =
        Roster.record_memory(%Roster.Note{
          session_id: session.id,
          npc_id: @wil,
          summary: "Ezzor asked about the mules.",
          tick: 19
        })

      sheet = Characters.sheet(session.id, @wil, character: "Ezzor")
      assert sheet =~ ~s("meeting": "has_met")
    end
  end
end
