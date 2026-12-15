defmodule TalesForge.Game.Turn.FactsOnceTest do
  # Issue #930: a turn's ledger facts pile up on the conn and are written once,
  # in the transaction that writes the turn row.
  use TalesForge.DataCase, async: false

  import Ecto.Query

  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Effects
  alias TalesForge.Game.Gm
  alias TalesForge.Game.Ledger
  alias TalesForge.Game.Ledger.NpcLead
  alias TalesForge.Game.Ledger.NpcOffer
  alias TalesForge.Game.Notice
  alias TalesForge.Game.Outcome
  alias TalesForge.Game.Place
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Reactions
  alias TalesForge.Game.Records.Persist
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State

  @pay "I pay Marta two silver for the ale"
  @pay_action %SingleAction{
    action_type: :spend,
    target: "marta_kellen",
    parameters: %{"amount_copper" => 20}
  }

  defp session(adventure, location, present) do
    {:ok, session} = Sessions.create_session(%{name: "Facts once", adventure_id: adventure})
    _started = Ledger.run(session.id, :start)

    world =
      session.world_state
      |> Map.put("location_id", location)
      |> put_in(["character", "location_id"], location)
      |> Map.put("present_npcs", present)

    %{session | world_state: world}
  end

  defp marta, do: session("crossroads_ledger", "weary_pilgrim", ["marta_kellen"])

  defp ledger_rows(id) do
    Repo.all(
      from e in SessionEvent,
        where: e.game_session_id == ^id and e.kind in ["ledger.fact", "ledger.refusal"],
        order_by: fragment("seq"),
        select: %{kind: e.kind, payload: e.payload}
    )
  end

  defp new_rows(id, before), do: Enum.drop(ledger_rows(id), length(before))

  # Runs the turn pipe by hand with a store adapter that records the ledger
  # rows in the database and the facts on the store input when it is called.
  defp pipe(session, text, action, opts) do
    me = self()

    store =
      Keyword.get(opts, :store, fn %Persist{} = store ->
        send(me, {:store_called, ledger_rows(session.id), store.ctx[:ledger]})
        {:ok, %{}}
      end)

    gm =
      Keyword.get(opts, :gm, fn _gm_turn -> {:ok, %GMReply{narrative: "Marta nods."}} end)

    adapters = %Effects{gm: gm, stream: fn _id, _chunk -> :ok end, store: store}
    player_action = %PlayerAction{overall_intent: text, action: action}

    {session, 1}
    |> State.new({text, player_action},
      adapters: adapters,
      flags: %{turn_apply_outcomes: true},
      role: :playtest
    )
    |> PremiseCheck.Step.check()
    |> Rolls.apply()
    |> Reactions.react()
    |> Place.settle()
    |> Notice.select()
    |> describe()
  end

  # The describe steps, which a failed conn skips (`TalesForge.Game.Turn`).
  defp describe(%State{halted: {:failed, _reason}} = turn), do: turn

  defp describe(turn) do
    turn
    |> Rolls.refused()
    |> Prompt.build()
    |> Gm.narrate()
    |> describe_after_gm()
  end

  defp describe_after_gm(%State{halted: {:failed, _reason}} = turn), do: turn

  defp describe_after_gm(turn) do
    turn
    |> NpcOffer.follow()
    |> NpcLead.follow()
    |> Outcome.persist()
  end

  describe "a turn that pays a person" do
    test "books the spend and purse facts on the conn, and writes no ledger row before the store" do
      s = marta()
      before = ledger_rows(s.id)

      turn = pipe(s, @pay, @pay_action, [])

      assert_received {:store_called, rows_at_store, {_ledger, facts}}
      assert rows_at_store == before
      assert Enum.map(facts, & &1.payload["fact"]) |> Enum.member?("spend")
      assert Enum.map(facts, & &1.payload["fact"]) |> Enum.member?("purse")
      assert length(turn.facts) == length(facts)
    end

    test "with the real store, the facts are in the table afterwards, in the order booked" do
      s = marta()
      before = ledger_rows(s.id)

      turn = pipe(s, @pay, @pay_action, store: &Persist.persist/1)

      assert {:ok, _payload} = turn.result
      written = new_rows(s.id, before)
      assert written != []
      assert written == Enum.map(turn.facts, &Map.take(&1, [:kind, :payload]))
    end
  end

  test "one transaction: when the turn insert fails, no ledger row of the turn remains" do
    s = marta()
    before = ledger_rows(s.id)

    # A turn row with this number exists already, so the turn insert fails.
    Repo.insert!(%TalesForge.Game.Schemas.Turn{
      game_session_id: s.id,
      turn_number: 1,
      player_action: "earlier",
      narrative: "earlier"
    })

    turn = pipe(s, @pay, @pay_action, store: &Persist.persist/1)

    assert {:error, _reason} = turn.result
    assert turn.facts != []
    assert ledger_rows(s.id) == before
  end

  test "a goods action with no command writes one refusal row, and the tick stays" do
    s = marta()
    before = ledger_rows(s.id)
    tick = Ledger.tick(Ledger.load(s.id))
    buy = %SingleAction{action_type: :buy, target: "marta_kellen", parameters: %{}}

    turn = pipe(s, "I haggle with Marta for a room", buy, store: &Persist.persist/1)

    assert {:ok, _payload} = turn.result
    assert [%{kind: "ledger.refusal"}] = new_rows(s.id, before)
    assert Ledger.tick(Ledger.load(s.id)) == tick
  end

  test "a turn whose GM call fails writes no ledger row" do
    s = marta()
    before = ledger_rows(s.id)

    turn =
      pipe(s, @pay, @pay_action,
        gm: fn _gm_turn -> {:error, :timeout} end,
        store: &Persist.persist/1
      )

    assert {:error, _reason} = State.result(turn)
    assert ledger_rows(s.id) == before
  end

  test "ledger_moved: a ledger row written after the turn read fails the turn, which writes nothing" do
    s = marta()
    me = Ledger.Cast.player(s.id)

    turn =
      pipe(s, @pay, @pay_action,
        gm: fn _gm_turn ->
          # A slash command writes the ledger while the GM writes.
          Ledger.run(s.id, {:earn, me, 1, "a gift"})
          {:ok, %GMReply{narrative: "Marta nods."}}
        end,
        store: &Persist.persist/1
      )

    assert {:error, :ledger_moved} = turn.result
    assert [] = Enum.filter(ledger_rows(s.id), &(&1.payload["why"] == @pay))
    assert Enum.count(ledger_rows(s.id), &(&1.payload["fact"] == "spend")) == 0
  end

  describe "Ledger.decide/2" do
    @rows [
      %{
        kind: "ledger.fact",
        tick: 0,
        actor: nil,
        payload: %{"fact" => "thing", "id" => "g", "name" => "G", "kind" => "person"}
      },
      %{
        kind: "ledger.fact",
        tick: 0,
        actor: nil,
        payload: %{"fact" => "purse", "who" => "g", "copper" => 10}
      }
    ]

    test "is pure: it decides on rows, with no database" do
      assert {{:ok, _reply}, new} = Ledger.decide(@rows, {:spend, "g", 4, nil, "a room"})
      assert Enum.map(new, & &1.payload["fact"]) == ["spend", "purse"]
      assert Enum.all?(new, &(&1.tick == 1))

      assert {{:refused, _reason}, [%{kind: "ledger.refusal", tick: 0}]} =
               Ledger.decide(@rows, {:spend, "g", 40, nil, "a room"})

      assert {@rows, []} = Ledger.decide(@rows, :ledger)
    end
  end
end
