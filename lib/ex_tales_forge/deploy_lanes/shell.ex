defmodule TalesForge.DeployLanes.Shell do
  @moduledoc """
  The small process and environment helpers the deploy lane CLIs share: run
  git, write to a GitHub Actions file named by an environment variable, and
  read an optional string input. The lane CLIs (`TalesForge.DeployLanes.CLI`,
  `TalesForge.DeployLanes.AutoCLI`, `TalesForge.DeployLanes.SecurityCLI`,
  `TalesForge.DeployLanes.Normal`) call these instead of keeping private
  copies; `TalesForge.DeployLanes.ShellGuardTest` fails on a new copy.
  """

  @doc """
  Runs `git` with `args` in the current directory and returns
  `{output, exit_status}`, stderr merged into the output.
  """
  @spec git([String.t()]) :: {String.t(), non_neg_integer()}
  def git(args), do: System.cmd("git", args, stderr_to_stdout: true)

  @doc """
  Appends `text` to the file named by the environment variable `var` (such as
  `GITHUB_OUTPUT` or `GITHUB_STEP_SUMMARY`). Returns `:ok` and does nothing
  when the variable is unset or empty, as it is outside GitHub Actions.
  Raises when the file cannot be written.
  """
  @spec append_env(String.t(), iodata()) :: :ok
  def append_env(var, text) do
    case System.get_env(var) do
      nil -> :ok
      "" -> :ok
      path -> File.write!(path, text, [:append])
    end
  end

  @doc """
  Returns `value` trimmed, or `nil` when it is `nil` or only whitespace.

      iex> TalesForge.DeployLanes.Shell.blank_to_nil("  abc123 ")
      "abc123"
      iex> TalesForge.DeployLanes.Shell.blank_to_nil("   ")
      nil
      iex> TalesForge.DeployLanes.Shell.blank_to_nil(nil)
      nil
  """
  @spec blank_to_nil(String.t() | nil) :: String.t() | nil
  def blank_to_nil(nil), do: nil

  def blank_to_nil(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end
end
