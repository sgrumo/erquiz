up:
	docker compose up -d

down:
	docker compose down

dev-api:
	docker compose up -d
	source .env && mix setup && mix phx.server
