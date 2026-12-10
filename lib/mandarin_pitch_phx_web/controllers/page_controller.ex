defmodule MandarinPitchPhxWeb.PageController do
  use MandarinPitchPhxWeb, :controller

  def home(conn, _params) do
    redirect(conn, to: ~p"/pitch")
  end
end
