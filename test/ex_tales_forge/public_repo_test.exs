defmodule TalesForge.PublicRepoTest do
  # The repo is public. A personal mail address in any tracked text file fails CI.
  use ExUnit.Case, async: true

  @personal_mail ~r/@(gmail|outlook|hotmail)\.com\b/i

  test "no tracked text file holds a personal mail address" do
    {files, 0} = System.cmd("git", ["ls-files", "-z"], cd: File.cwd!())

    hits =
      for path <- String.split(files, <<0>>, trim: true),
          File.regular?(path),
          text = File.read!(path),
          String.valid?(text),
          Regex.match?(@personal_mail, text),
          do: path

    assert hits == []
  end
end
