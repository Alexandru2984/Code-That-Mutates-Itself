defmodule EvolvingMindsWeb.Observers do
  @moduledoc """
  Counts distinct visitors with an open live page on this node.

  Entries belong to the LiveView process that joined, so they disappear
  with it. Only the opaque budget key is stored.
  """

  def child_spec(_), do: Registry.child_spec(keys: :duplicate, name: __MODULE__)

  def join(visitor_key) when is_binary(visitor_key) do
    Registry.register(__MODULE__, :observer, visitor_key)
    :ok
  end

  def join(_), do: :ok

  def count do
    __MODULE__
    |> Registry.select([{{:_, :_, :"$1"}, [], [:"$1"]}])
    |> Enum.uniq()
    |> length()
  end
end
