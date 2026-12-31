from state import BotState


class FakePipeline:
    def __init__(self, redis_client):
        self._redis = redis_client
        self._ops = []

    def set(self, key, value):
        self._ops.append(lambda: self._redis.set(key, value))
        return self

    def hset(self, key, mapping):
        self._ops.append(lambda: self._redis.hset(key, mapping=mapping))
        return self

    def delete(self, key):
        self._ops.append(lambda: self._redis.delete(key))
        return self

    def execute(self):
        for op in self._ops:
            op()
        self._ops.clear()


class FakeRedis:
    def __init__(self):
        self.data = {}
        self.hashes = {}

    def get(self, key):
        return self.data.get(key)

    def set(self, key, value):
        self.data[key] = str(value)

    def delete(self, key):
        self.data.pop(key, None)
        self.hashes.pop(key, None)

    def exists(self, key):
        return int(key in self.data or key in self.hashes)

    def hset(self, key, mapping):
        self.hashes.setdefault(key, {}).update(mapping)

    def hgetall(self, key):
        return dict(self.hashes.get(key, {}))

    def pipeline(self):
        return FakePipeline(self)


def test_outbox_chat_id_roundtrip():
    state = BotState(FakeRedis())

    assert state.get_outbox_chat_id() is None

    state.set_outbox_chat_id(-1001234567890)
    assert state.get_outbox_chat_id() == -1001234567890

    state.set_outbox_chat_id(None)
    assert state.get_outbox_chat_id() is None


def test_ban_and_unban_user():
    state = BotState(FakeRedis())

    user_token, ban_token = state.ban_user(
        user_id=123,
        reason="spam",
        intention="bad intention",
        admin_id=456,
    )

    assert state.is_user_banned(123)
    assert state.get_ban_token_by_user(123) == ban_token

    info = state.get_ban_info_by_ban_token(ban_token)
    assert info["user_token"] == user_token
    assert info["reason"] == "spam"
    assert info["intention"] == "bad intention"
    assert info["admin_id"] == 456
    assert float(info["timestamp"]) > 0

    assert state.unban_user(ban_token) is True
    assert not state.is_user_banned(123)
    assert state.get_ban_token_by_user(123) is None
    assert state.get_ban_info_by_ban_token(ban_token) == {}


def test_banning_existing_user_returns_same_token():
    state = BotState(FakeRedis())

    _, first_token = state.ban_user(123, "reason", "intention", 456)
    _, second_token = state.ban_user(123, "new reason", "new intention", 789)

    assert second_token == first_token


def test_unban_unknown_token_returns_false():
    state = BotState(FakeRedis())

    assert state.unban_user("does-not-exist") is False
