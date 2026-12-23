defmodule TalesForge.Game.Chronicle.TalkPickupTest do
  @moduledoc """
  Issue #1201: a pickup through Talk gives the narrator the INT reasoning cue
  and the item appearances, and no memory rows. The adapter is the Talk stub.
  """
  # async: false - sets :chronicle_talk_pid in Application env
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario, except: [last: 1]

  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Context.Clues
  alias TalesForge.Game.Context.Reasoning

  setup do
    Application.put_env(:ex_tales_forge, :chronicle_talk_pid, self())
    on_exit(fn -> Application.delete_env(:ex_tales_forge, :chronicle_talk_pid) end)

    s = new(:tin_valley)

    s =
      seed(s, [
        %{"fact" => "at", "thing" => s.actor, "place" => "old_adit"},
        %{"fact" => "skills", "who" => s.actor, "skills" => %{}, "stats" => %{"INT" => 17}}
      ])

    %{s: s}
  end

  defp capture(s, input) do
    _said = Talk.player(s.session, s.actor, input)
    assert_received {:llm_speak, system, user}
    {system, user}
  end

  defp prompt(s, input) do
    {system, user} = capture(s, input)
    system <> "\n" <> user
  end

  test "a single-item pickup prompt has the appearance, the INT 17 cue and the clue section",
       %{s: s} do
    text = prompt(s, "/pick up water-gate pin")

    clues = [
      %{
        "name" => "Iron water-gate pin",
        "appearance" => "an oiled iron water-gate pin wrapped in waxed cloth"
      }
    ]

    assert text =~ "an oiled iron water-gate pin wrapped in waxed cloth"
    assert text =~ Reasoning.cue(17)
    assert text =~ Clues.section(%{clues: clues})
    refute text =~ ~s("fact":"memory")
  end

  test "a bundle pickup prompt has each item appearance and the clue section", %{s: s} do
    text = prompt(s, "/pick up the bundle")

    for a <- [
          "an oiled iron water-gate pin wrapped in waxed cloth",
          "an oiled iron wagon pin wrapped in waxed cloth",
          "a waxed tally slip stamped with the Miners' Guild seal"
        ],
        do: assert(text =~ a)

    assert text =~ Reasoning.cue(17)
    assert text =~ "## Items the character picks up or inspects now"
    refute text =~ ~s("fact":"memory")
  end

  test "picking up the guild tally slip has the visible appearance, asks for plain prose and does not name Osric",
       %{s: s} do
    {system, user} = capture(s, "/pick up guild tally slip")
    text = system <> "\n" <> user

    assert system =~ "Write plain prose, with no Markdown marks."

    assert user =~
             "a waxed tally slip stamped with the Miners' Guild seal and several wagon dates in a neat hand"

    refute text =~ "Osric"
  end

  test "picking up the bundle asks for plain prose and does not name Osric", %{s: s} do
    {system, user} = capture(s, "/pick up the bundle")
    text = system <> "\n" <> user

    assert system =~ "Write plain prose, with no Markdown marks."

    assert user =~
             "a waxed tally slip stamped with the Miners' Guild seal and several wagon dates in a neat hand"

    refute text =~ "Osric"
  end

  test "a command that picks up no item has no clue section", %{s: s} do
    refute prompt(s, "/look") =~ "## Items the character picks up or inspects now"
  end
end
