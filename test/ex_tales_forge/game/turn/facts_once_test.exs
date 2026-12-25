defmodule TalesForge.Game.Turn.FactsOnceTest do
  # Issue #930: a turn's chronicle facts pile up on the conn and are written once,
  # in the transaction that writes the turn row.
  use TalesForge.DataCase, async: false

  @moduletag :capture_log

  import Ecto.Query

  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Effects
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Records.Persist
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn

  @pay "I pay Marta two silver for the ale"
  @pay_action %SingleAction{
    action_type: :spend,
    target: "marta_kellen",
    parameters: %{"amount_copper" => 20}
  }

  # A session of `adventure` with the character at `location` and `present`
  # there, stored, so that `Turn.run/3` loads it as production does.
  defp session(adventure, location, present) do
    {:ok, session} = Sessions.create_session(%{name: "Facts once", adventure_id: adventure})
    _started = Chronicle.run(session.id, :start)

    world =
      session.world_state
      |> Map.put("location_id", location)
      |> put_in(["character", "location_id"], location)
      |> Map.put("present_npcs", present)

    session |> Ecto.Changeset.change(world_state: world) |> Repo.update!()
  end

  defp marta, do: session("crossroads_ledger", "weary_pilgrim", ["marta_kellen"])

  defp chronicle_rows(id) do
    Repo.all(
      from e in SessionEvent,
        where: e.game_session_id == ^id and e.kind in ["chronicle.fact", "chronicle.refusal"],
        order_by: fragment("seq"),
        select: %{kind: e.kind, payload: e.payload}
    )
  end

  defp new_rows(id, before), do: Enum.drop(chronicle_rows(id), length(before))

  # Plays one turn through `Turn.run/3`, with the adapters in the options.
  # The store adapter sends the chronicle rows in the database and the conn's
  # facts when it is called, then runs `store` (the real `Persist` if not
  # given).
  defp play(%GameSession{id: id}, text, action, opts \\ []) do
    me = self()
    store = Keyword.get(opts, :store, &Persist.persist/1)

    adapters = %Effects{
      gm: Keyword.get(opts, :gm, fn _gm_turn -> {:ok, %GMReply{narrative: "Marta nods."}} end),
      stream: fn _id, _chunk -> :ok end,
      store: fn %Persist{ctx: %{chronicle: {_chronicle, facts}}} = input ->
        send(me, {:store_called, chronicle_rows(id), facts})
        store.(input)
      end
    }

    action = PlayerAction.encode(%PlayerAction{overall_intent: text, action: action})

    Turn.run(id, {text, action},
      adapters: adapters,
      role: :playtest
    )
  end

  describe "a turn that pays a person" do
    test "books the spend and purse facts on the conn, and writes no chronicle row before the store" do
      s = marta()
      before = chronicle_rows(s.id)

      assert {:ok, _payload} = play(s, @pay, @pay_action)

      assert_received {:store_called, rows_at_store, facts}
      assert rows_at_store == before
      assert "spend" in Enum.map(facts, & &1.payload["fact"])
      assert "purse" in Enum.map(facts, & &1.payload["fact"])
    end

    test "with the real store, the facts are in the table afterwards, in the order booked" do
      s = marta()
      before = chronicle_rows(s.id)

      assert {:ok, _payload} = play(s, @pay, @pay_action)

      assert_received {:store_called, _rows_at_store, facts}
      written = new_rows(s.id, before)
      assert written != []
      assert written == Enum.map(facts, &Map.take(&1, [:kind, :payload]))
    end
  end

  test "one transaction: when the turn insert fails, no chronicle row of the turn remains" do
    s = marta()
    before = chronicle_rows(s.id)

    # A turn row with this number exists already, so the turn insert fails.
    Repo.insert!(%TalesForge.Game.Schemas.Turn{
      game_session_id: s.id,
      turn_number: 1,
      player_action: "earlier",
      narrative: "earlier"
    })

    assert {:error, _reason} =
             play(s, @pay, @pay_action, store: &Persist.persist(%{&1 | number: 1}))

    assert_received {:store_called, _rows_at_store, facts}
    assert facts != []
    assert chronicle_rows(s.id) == before
  end

  test "a goods action with no command writes one refusal row, and the tick stays" do
    s = marta()
    before = chronicle_rows(s.id)
    tick = Chronicle.tick(Chronicle.load(s.id))
    buy = %SingleAction{action_type: :buy, target: "marta_kellen", parameters: %{}}

    assert {:ok, _payload} = play(s, "I haggle with Marta for a room", buy)

    assert [%{kind: "chronicle.refusal"}] = new_rows(s.id, before)
    assert Chronicle.tick(Chronicle.load(s.id)) == tick
  end

  test "a turn whose /ask is refused writes the refusal row and the turn row, with no chronicle_moved" do
    s = marta()
    before = chronicle_rows(s.id)
    ask = %SingleAction{action_type: :speak, target: "marta_kellen"}

    assert {:ok, _payload} = play(s, "/ask marta about nosuchlead", ask)

    assert [%{kind: "chronicle.refusal", payload: refusal}] =
             Enum.reject(new_rows(s.id, before), &match?(%{payload: %{"fact" => "memory"}}, &1))

    assert inspect(refusal) =~ "nosuchlead"
    assert Repo.exists?(from t in TalesForge.Game.Schemas.Turn, where: t.game_session_id == ^s.id)
  end

  test "a turn whose GM call fails writes no chronicle row" do
    s = marta()
    before = chronicle_rows(s.id)

    assert {:error, _reason} =
             play(s, @pay, @pay_action, gm: fn _gm_turn -> {:error, :timeout} end)

    assert chronicle_rows(s.id) == before
  end

  test "chronicle_moved: a chronicle row written after the turn read fails the turn, which writes nothing" do
    s = marta()
    me = Chronicle.Cast.player(s.id)

    gm = fn _gm_turn ->
      # A slash command writes the chronicle while the GM writes.
      Chronicle.run(s.id, {:earn, me, 1, "a gift"})
      {:ok, %GMReply{narrative: "Marta nods."}}
    end

    assert {:error, :chronicle_moved} = play(s, @pay, @pay_action, gm: gm)
    assert [] = Enum.filter(chronicle_rows(s.id), &(&1.payload["why"] == @pay))
    assert Enum.count(chronicle_rows(s.id), &(&1.payload["fact"] == "spend")) == 0
  end

  describe "a lead the GM offers (Lead)" do
    @pitch ~s(Brenna grins. "Osric Vane up in the Market Square buys village shares in the mine and pays good coin to hire steel.")

    setup do
      Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{
        @pitch => "offer_lead osric_shares"
      })

      on_exit(fn -> Application.delete_env(:ex_tales_forge, :chronicle_talk_reads) end)
    end

    test "is booked on the conn, is not in the table before the store, and is in it after" do
      {:ok, s} = Sessions.create_session(%{name: "Facts once lead", adventure_id: "tin_valley"})
      _started = Chronicle.run(s.id, :start)
      speak = %SingleAction{action_type: :speak, target: "innkeep"}

      assert {:ok, _payload} =
               play(s, "Any work around here?", speak,
                 gm: fn _gm_turn -> {:ok, %GMReply{narrative: @pitch}} end
               )

      assert_received {:store_called, rows_at_store, facts}

      assert [%{"hook" => "osric_shares"}] =
               for(%{payload: %{"fact" => "hook.offered"} = fact} <- facts, do: fact)

      assert Hooks.offered(rows_at_store) == []
      assert [%{"hook" => "osric_shares"}] = Hooks.offered(Chronicle.load(s.id))
    end
  end

  describe "Chronicle.decide/2" do
    @rows [
      %{
        kind: "chronicle.fact",
        tick: 0,
        actor: nil,
        payload: %{"fact" => "thing", "id" => "g", "name" => "G", "kind" => "person"}
      },
      %{
        kind: "chronicle.fact",
        tick: 0,
        actor: nil,
        payload: %{"fact" => "purse", "who" => "g", "copper" => 10}
      }
    ]

    test "is pure: it decides on rows, with no database" do
      assert {{:ok, _reply}, new} = Chronicle.decide(@rows, {:spend, "g", 4, nil, "a room"})
      assert Enum.map(new, & &1.payload["fact"]) == ["spend", "purse"]
      assert Enum.all?(new, &(&1.tick == 1))

      assert {{:refused, _reason}, [%{kind: "chronicle.refusal", tick: 0}]} =
               Chronicle.decide(@rows, {:spend, "g", 40, nil, "a room"})

      assert {@rows, []} = Chronicle.decide(@rows, :chronicle)
    end
  end
end
