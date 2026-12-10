defmodule MandarinPitchPhxWeb.ErrorJSONTest do
  use MandarinPitchPhxWeb.ConnCase, async: true

  test "renders 404" do
    assert MandarinPitchPhxWeb.ErrorJSON.render("404.json", %{}) == %{errors: %{detail: "Not Found"}}
  end

  test "renders 500" do
    assert MandarinPitchPhxWeb.ErrorJSON.render("500.json", %{}) ==
             %{errors: %{detail: "Internal Server Error"}}
  end
end
