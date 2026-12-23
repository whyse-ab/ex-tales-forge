defmodule TalesForge.Game.TalesTest do
  use TalesForge.DataCase, async: true

  import Ecto.Query, only: [from: 2]

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Tales
  alias TalesForge.Game.Tales.{Tale, Viewer}
  alias TalesForge.Repo

  defp viewer(owner, team? \\ false),
    do: %Viewer{owner: owner, team?: team?, label: "player"}

  describe "latest_active/1" do
    test "returns nil when the viewer has no resumable tales" do
      assert Tales.latest_active(viewer("p-empty")) == nil

      {:ok, ended} = Sessions.create_session(%{adventure_id: "tin_valley", owner: "p-ended"})

      from(s in GameSession, where: s.id == ^ended.id)
      |> Repo.update_all(set: [status: "completed"])

      {:ok, dead} = Sessions.create_session(%{adventure_id: "tin_valley", owner: "p-ended"})
      from(s in GameSession, where: s.id == ^dead.id) |> Repo.update_all(set: [status: "dead"])

      assert Tales.latest_active(viewer("p-ended")) == nil
    end

    test "returns an active or paused session with adventure_title" do
      {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley", owner: "p-act"})

      from(s in GameSession, where: s.id == ^session.id)
      |> Repo.update_all(set: [status: "paused"])

      assert %Tale{
               kind: :session,
               id: id,
               adventure_title: "Swords of Tin Valley",
               status: :paused
             } = Tales.latest_active(viewer("p-act"))

      assert id == session.id
    end

    test "returns an unfinished character draft when it is the most recent resumable tale" do
      owner = "p-draft"
      {:ok, older} = Sessions.create_session(%{adventure_id: "tin_valley", owner: owner})
      past = DateTime.add(DateTime.utc_now(), -3600, :second)
      from(s in GameSession, where: s.id == ^older.id) |> Repo.update_all(set: [updated_at: past])

      draft =
        "tin_valley"
        |> CC.new()
        |> then(fn d ->
          {:ok, parts} = CC.Parts.put(d.parts, {"name", "Aldric", "Aldric"}, :player)
          %{d | parts: parts}
        end)

      {:ok, draft_id} = TalesForge.Characters.Drafts.create(owner, draft)

      assert %Tale{
               kind: :draft,
               id: ^draft_id,
               adventure_id: "tin_valley",
               adventure_title: "Swords of Tin Valley",
               name: "Aldric",
               status: :unfinished
             } = Tales.latest_active(viewer(owner))
    end
  end
end
