up:
	docker compose up -d

down:
	docker compose down

dev-api:
	docker compose up -d
	mix setup
	mix phx.server
