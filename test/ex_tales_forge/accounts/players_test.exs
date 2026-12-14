defmodule TalesForge.Accounts.PlayersTest do
  use TalesForge.DataCase, async: false

  import Ecto.Query

  alias TalesForge.Accounts.Players
  alias TalesForge.Accounts.Players.{AdmitRule, Player, Profile}
  alias TalesForge.AI.Calls
  alias TalesForge.Schemas.AICall
  alias TalesForge.Turn.Sessions

  doctest TalesForge.Accounts.Players

  defp profile(id, opts \\ []) do
    %Profile{
      x_user_id: id,
      x_username: Keyword.get(opts, :username, "user#{id}")
    }
  end

  defp add_rule!(kind, value),
    do: %AdmitRule{} |> AdmitRule.changeset(%{kind: kind, value: value}) |> Repo.insert!()

  describe "the admit rules" do
    test "the seeded rule admits Fredrik's X id, by id" do
      assert {:ok, %Player{status: "admitted", admit_reason: "x_user_id"}} =
               Players.sign_in(profile("480345779", username: "renamed"))
    end

    test "a user that no rule matches goes to the waitlist" do
      assert {:ok, %Player{status: "waitlisted", admit_reason: nil}} =
               Players.sign_in(profile("111", username: "fpahlen"))
    end

    test "an email-domain or org-id rule is rejected and does not admit" do
      assert {:error, changeset} =
               %AdmitRule{}
               |> AdmitRule.changeset(%{kind: "email_domain", value: "whyse.se"})
               |> Repo.insert()

      assert %{kind: ["is invalid"]} = errors_on(changeset)

      assert {:error, changeset} =
               %AdmitRule{}
               |> AdmitRule.changeset(%{kind: "org_user_id", value: "900"})
               |> Repo.insert()

      assert %{kind: ["is invalid"]} = errors_on(changeset)

      assert {:ok, %Player{status: "waitlisted"}} = Players.sign_in(profile("201"))
    end

    test "a rule added later admits a waitlisted player at the next sign-in" do
      assert {:ok, %Player{status: "waitlisted"}} = Players.sign_in(profile("301"))
      add_rule!("x_user_id", "301")
      assert {:ok, %Player{status: "admitted"}} = Players.sign_in(profile("301"))
    end
  end

  describe "sign_in/1" do
    test "a second sign-in updates the handle and keeps one row; no email is stored" do
      {:ok, first} = Players.sign_in(profile("401", username: "old"))
      {:ok, second} = Players.sign_in(profile("401", username: "new"))

      assert first.id == second.id
      assert second.x_username == "new"
      assert Repo.aggregate(Player, :count) == 1
      refute :confirmed_email_domain in Player.__schema__(:fields)
      refute Player.__schema__(:fields) |> Enum.any?(&(&1 in [:confirmed_email, :token]))

      assert Repo.one(
               from(p in "players",
                 where: p.x_user_id == "401",
                 select: p.confirmed_email_domain
               )
             ) == nil
    end

    test "an admitted player stays in after the rules change; a revoked one is refused" do
      rule = add_rule!("x_user_id", "501")
      {:ok, player} = Players.sign_in(profile("501"))
      Repo.delete!(rule)

      assert {:ok, %Player{status: "admitted"}} = Players.sign_in(profile("501"))

      {:ok, _} = Players.revoke(player.id)
      assert Players.sign_in(profile("501")) == {:error, :revoked}
      assert Players.get_admitted(player.id) == nil
    end
  end

  test "approve/2 admits a waitlisted player at once" do
    {:ok, player} = Players.sign_in(profile("601"))
    assert Players.get_admitted(player.id) == nil

    assert {:ok,
            %Player{status: "admitted", admit_reason: "admin", admitted_by: "founder@example.com"}} =
             Players.approve(player.id, "founder@example.com")

    assert %Player{} = Players.get_admitted(player.id)
    assert Players.approve("not-a-uuid", "x") == {:error, :not_found}
  end

  describe "delete/1" do
    alias TalesForge.Characters.Drafts
    alias TalesForge.Characters.Drafts.StoredDraft
    alias TalesForge.Characters.Schemas.GameCharacter
    alias TalesForge.Turn.Schemas.GameSession
    alias TalesForge.Turn.Schemas.Turn

    # A player with a session (turn, character, AI call, queued job) and a draft.
    defp populate!(x_id) do
      {:ok, player} = Players.sign_in(profile(x_id, username: "u#{x_id}"))

      {:ok, session} =
        Sessions.create_session(%{adventure_id: "tin_valley", owner: player.id})

      Repo.insert!(%Turn{
        game_session_id: session.id,
        turn_number: 1,
        player_action: "secret words"
      })

      spend!(session.id, 5)

      {:ok, draft_id} =
        Drafts.create(player.id, TalesForge.Characters.Creation.new("tin_valley"))

      Repo.insert!(%AICall{
        draft_id: draft_id,
        purpose: "creation",
        model: "m",
        status: "ok",
        latency_ms: 1
      })

      Repo.insert!(
        Oban.Job.new(%{"session_id" => session.id, "player_action" => "secret words"},
          worker: "X",
          queue: "llm",
          state: "completed"
        )
      )

      {player, session, draft_id}
    end

    defp rows(%{player: p, session: s, draft_id: d}) do
      [
        Repo.aggregate(from(x in Player, where: x.id == ^p.id), :count),
        Repo.aggregate(from(x in GameSession, where: x.owner == ^p.id), :count),
        Repo.aggregate(from(x in Turn, where: x.game_session_id == ^s.id), :count),
        Repo.aggregate(from(x in GameCharacter, where: x.game_session_id == ^s.id), :count),
        Repo.aggregate(
          from(x in AICall, where: x.game_session_id == ^s.id or x.draft_id == ^d),
          :count
        ),
        Repo.aggregate(from(x in StoredDraft, where: x.owner == ^p.id), :count),
        Repo.aggregate(
          from(x in Oban.Job, where: fragment("?->>'session_id'", x.args) == ^s.id),
          :count
        )
      ]
    end

    test "removes the player and all that is tied to the player, and keeps other players' data" do
      {mine, my_session, my_draft} = populate!("1001")
      {other, other_session, other_draft} = populate!("1002")
      ctx = fn p, s, d -> %{player: p, session: s, draft_id: d} end

      assert Enum.all?(rows(ctx.(mine, my_session, my_draft)), &(&1 >= 1))
      before = rows(ctx.(other, other_session, other_draft))

      assert {:ok, %{sessions: 1, drafts: 1}} = Players.delete(mine.id)

      assert rows(ctx.(mine, my_session, my_draft)) == List.duplicate(0, 7)
      assert rows(ctx.(other, other_session, other_draft)) == before
      assert Players.delete(mine.id) == {:error, :not_found}
    end

    test "finds a player by handle, and removes the admit rule for the X id" do
      add_rule!("x_user_id", "1003")
      {player, session, draft_id} = populate!("1003")
      assert {:ok, %{admit_rules: 1}} = Players.delete("@u1003")
      assert rows(%{player: player, session: session, draft_id: draft_id}) == List.duplicate(0, 7)
      refute Repo.get_by(AdmitRule, kind: "x_user_id", value: "1003")
    end
  end

  describe "the D7 caps for a player's sessions" do
    setup do
      saved = Application.get_env(:ex_tales_forge, :ai_spend_caps)
      on_exit(fn -> Application.put_env(:ex_tales_forge, :ai_spend_caps, saved) end)

      Application.put_env(:ex_tales_forge, :ai_spend_caps,
        session_micro_usd: 1_000_000,
        day_micro_usd: 10_000_000
      )
    end

    defp spend!(session_id, micro_usd) do
      Repo.insert!(%AICall{
        game_session_id: session_id,
        purpose: "gm",
        model: "grok-4.3",
        status: "ok",
        latency_ms: 1,
        cost_micro_usd: micro_usd
      })
    end

    test "$1 stops one session, and $10 a day stops every session" do
      {:ok, player} = Players.sign_in(profile("480345779"))
      {:ok, one} = Sessions.create_session(%{adventure_id: "tin_valley", owner: player.id})
      {:ok, two} = Sessions.create_session(%{adventure_id: "tin_valley", owner: player.id})

      spend!(one.id, 1_000_000)
      assert Calls.check_spend_caps(one.id) == {:error, {:session, 1_000_000, 1_000_000}}
      assert Calls.check_spend_caps(two.id) == :ok

      spend!(nil, 9_000_000)
      assert Calls.check_spend_caps(two.id) == {:error, {:day, 10_000_000, 10_000_000}}
    end
  end
end
