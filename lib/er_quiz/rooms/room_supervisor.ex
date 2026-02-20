defmodule ErQuiz.Rooms.RoomSupervisor do
  @moduledoc "DynamicSupervisor for quiz room processes."

  use DynamicSupervisor

  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts) do
    DynamicSupervisor.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end

  @spec start_room(map()) :: DynamicSupervisor.on_start_child()
  def start_room(opts) do
    DynamicSupervisor.start_child(__MODULE__, {ErQuiz.Rooms.RoomServer, opts})
  end

  @spec stop_room(String.t()) :: :ok | {:error, :room_not_found}
  def stop_room(room_id) do
    case Registry.lookup(ErQuiz.Rooms.Registry, room_id) do
      [{pid, _}] -> DynamicSupervisor.terminate_child(__MODULE__, pid)
      [] -> {:error, :room_not_found}
    end
  end
end
