defmodule TalesForgeWeb.InnSocket do
  @moduledoc """
  Authenticates the 3D Valley Inn with a signed viewer token or a reviewer code.
  """
  use Phoenix.Socket

  channel "inn:valley", TalesForgeWeb.InnChannel

  @impl true
  def connect(%{"token" => token}, socket, _connect_info) when is_binary(token) do
    case Phoenix.Token.verify(TalesForgeWeb.Endpoint, "inn_socket", token, max_age: 86_400) do
      {:ok, %{owner: owner, team?: team?}} when is_binary(owner) and is_boolean(team?) ->
        {:ok, assign(socket, owner: owner, team?: team?)}

      _ ->
        :error
    end
  end

  def connect(%{"code" => code}, socket, _connect_info) when is_binary(code) do
    case TalesForge.Accounts.check_reviewer_code(code) do
      {:ok, owner} -> {:ok, assign(socket, owner: owner, team?: false)}
      :error -> :error
    end
  end

  def connect(_params, _socket, _connect_info), do: :error

  @impl true
  def id(_socket), do: nil
end
