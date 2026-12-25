defmodule TalesForgeWeb.PlayLive.LeaveTest do
  # #1259: when a character walks out via real leave, Present drops them on the
  # same turn without waiting for a follow-up turn or reload.
  # async: false - stub_llm sets the global LLM_PROVIDER and XAI_API_KEY env
  use TalesForgeWeb.ConnCase, async: false

  import Ecto.Query
  import Phoenix.LiveViewTest
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Characters
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.CharacterTalk, as: GameTalk
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @aldo "aldo_of_brennick"
  @pins ["wagon_pin", "water_gate_pin"]
  @reply ~s(Aldo sets his mug down and heads out to Tin Valley village. "We are done here.")

  setup %{conn: conn} do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    {:ok, session} = Sessions.create_session(%{name: "Leave", adventure_id: "tin_valley"})
    _ = Chronicle.run(session.id, :start)

    :ok =
      GameTalk.setup(session.id, @aldo, %{
        place: "valley_inn",
        trust: 0.0,
        items: @pins,
        witnesses: [],
        known: true
      })

    aldo_id = Session.id(session.id, @aldo)
    player_id = Cast.player(session.id)

    _ =
      Chronicle.run(
        session.id,
        {:seed, [%{"fact" => "knows", "who" => player_id, "person" => aldo_id}]}
      )

    Repo.update_all(
      from(c in GameCharacter, where: c.game_session_id == ^session.id and c.slug == ^@aldo),
      set: [location_id: "valley_inn"]
    )

    present = Characters.sync_present(session.id, "valley_inn")
    world = Map.put(session.world_state, "present_npcs", present)
    session |> GameSession.changeset(%{world_state: world}) |> Repo.update!()

    on_exit(fn ->
      if pid = Instance.whereis(session.id), do: GenServer.stop(pid)
    end)

    test_pid = self()

    stub_llm(fn
      kind, user, _system when kind in [:gm, :character_voice] ->
        send(test_pid, {:prompt, kind, user})
        %{"narrative" => @reply}

      _kind, _user, _system ->
        :default
    end)

    %{conn: conn, id: session.id}
  end

  test "Present drops Aldo immediately on the leave turn without another turn or reload", %{
    conn: conn,
    id: id
  } do
    {:ok, view, _html} = live(log_in_admin(conn), ~p"/play/#{id}")
    assert has_element?(view, ~s(ul.grid [data-character="#{@aldo}"]), "Aldo of Brennick")

    {final_view, leave_prompt} =
      Enum.reduce_while(1..8, view, fn n, current_view ->
        current_view =
          if n == 1 do
            current_view
          else
            # In tests Oban runs inline, so turn_processing can arrive after
            # turn_completed; reload only before submitting the next turn.
            {:ok, fresh_view, _html} = live(log_in_admin(conn), ~p"/play/#{id}")
            fresh_view
          end

        msg =
          "/say Aldo, turn #{n}: these pins came from the tunnel. Tell me the truth. to Aldo of Brennick"

        current_view |> form("#action-form", %{message: msg}) |> render_submit()
        _ = render(current_view)

        assert_received {:prompt, :character_voice, prompt}

        if prompt =~ "You leave now and go to Tin Valley village." do
          {:halt, {current_view, prompt}}
        else
          {:cont, current_view}
        end
      end)

    assert leave_prompt =~ "Name Tin Valley village in your reply as you walk out."
    refute has_element?(final_view, ~s(ul.grid [data-character="#{@aldo}"]))

    persisted = Repo.get!(GameSession, id)
    refute @aldo in (persisted.world_state["present_npcs"] || [])
  end
end
