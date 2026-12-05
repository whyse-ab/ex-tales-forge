defmodule TalesForge.ReviewerAuth.Boot do
  @moduledoc false

  require Logger

  alias TalesForge.ReviewerAuth
  alias TalesForge.Tales.Viewer

  @min_code_length 20
  @session_key "reviewer"

  @spec session_key() :: String.t()
  def session_key, do: @session_key

  @spec accept_code(term()) :: {:ok, String.t()} | :blank | :too_short
  def accept_code(code) when is_binary(code) do
    trimmed = String.trim(code)

    cond do
      trimmed == "" -> :blank
      String.length(trimmed) < @min_code_length -> :too_short
      true -> {:ok, trimmed}
    end
  end

  def accept_code(_code), do: :blank

  @spec log_setup(term()) :: :ok
  def log_setup(raw \\ System.get_env("REVIEWER_ACCESS_CODE")) do
    if accept_code(raw) == :too_short do
      Logger.warning(
        "REVIEWER_ACCESS_CODE is shorter than #{@min_code_length} characters; the reviewer login stays off."
      )
    end

    :ok
  end

  @spec new_owner() :: String.t()
  def new_owner,
    do: "reviewer:" <> Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)

  @spec owner?(term()) :: boolean()
  def owner?("reviewer:" <> rest), do: rest != ""
  def owner?(_value), do: false

  @spec viewer(map()) :: Viewer.t() | nil
  def viewer(%{@session_key => owner}) do
    if owner?(owner) and ReviewerAuth.enabled?() do
      %Viewer{owner: owner, team?: false, label: "Reviewer"}
    end
  end

  def viewer(_session), do: nil
end
