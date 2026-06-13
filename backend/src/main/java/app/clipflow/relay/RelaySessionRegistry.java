package app.clipflow.relay;

import org.springframework.stereotype.Component;
import org.springframework.web.socket.WebSocketSession;

import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

@Component
public class RelaySessionRegistry {

    // accountId -> (deviceId -> session)
    private final ConcurrentHashMap<String, ConcurrentHashMap<String, WebSocketSession>> sessions
            = new ConcurrentHashMap<>();

    public void register(String accountId, String deviceId, WebSocketSession session) {
        sessions.computeIfAbsent(accountId, k -> new ConcurrentHashMap<>())
                .put(deviceId, session);
    }

    public void unregister(String accountId, String deviceId) {
        ConcurrentHashMap<String, WebSocketSession> deviceMap = sessions.get(accountId);
        if (deviceMap != null) {
            deviceMap.remove(deviceId);
            if (deviceMap.isEmpty()) {
                sessions.remove(accountId, deviceMap);
            }
        }
    }

    public Optional<WebSocketSession> getSession(String accountId, String deviceId) {
        ConcurrentHashMap<String, WebSocketSession> deviceMap = sessions.get(accountId);
        if (deviceMap == null) return Optional.empty();
        return Optional.ofNullable(deviceMap.get(deviceId));
    }

    /** Returns all sessions for the account EXCEPT the excluded deviceId. */
    public List<WebSocketSession> getOtherSessions(String accountId, String excludeDeviceId) {
        ConcurrentHashMap<String, WebSocketSession> deviceMap = sessions.get(accountId);
        if (deviceMap == null) return List.of();
        return deviceMap.entrySet().stream()
                .filter(e -> !e.getKey().equals(excludeDeviceId))
                .map(Map.Entry::getValue)
                .toList();
    }

    /** Returns deviceIds that belong to the account but have NO active session. */
    public List<String> getOfflineDeviceIds(String accountId, List<String> targetDeviceIds) {
        ConcurrentHashMap<String, WebSocketSession> deviceMap = sessions.getOrDefault(accountId, new ConcurrentHashMap<>());
        return targetDeviceIds.stream()
                .filter(id -> !deviceMap.containsKey(id))
                .toList();
    }

    public boolean isOnline(String accountId, String deviceId) {
        return getSession(accountId, deviceId).isPresent();
    }
}
