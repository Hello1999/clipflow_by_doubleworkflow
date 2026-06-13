# ClipFlow — Plan 2: 后端 WebSocket Relay + 离线队列 + 推送通知

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 Plan 1 的账号/设备/JWT 基础上，为 ClipFlow 后端添加 WebSocket 中继端点、离线消息队列（TTL）、Pro 配额执行，以及推送通知 stub（FCM/APNs）。

**Architecture:** 客户端通过 `ws://<host>/ws/relay?deviceId=xxx` 建立 WebSocket 连接，JWT 在 HTTP 握手阶段由 `JwtHandshakeInterceptor` 验证。`RelayWebSocketHandler` 维护内存中的 session 注册表，直接路由在线设备的帧；离线目标的消息持久化到 `relay_messages` 表（带 TTL），设备重连时自动投递。服务端只转发不透明密文，不解密 payload。

**Tech Stack:** Spring Boot 3.3.5, Java 21, spring-boot-starter-websocket, Spring WebSocket (`TextWebSocketHandler`), H2（测试）/ PostgreSQL 16（生产）, JUnit 5 + MockMvc + `StandardWebSocketClient`

> ⚠️ **环境警告（必读）：** 所有 `./mvnw` 命令必须加前缀：
> ```bash
> JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw ...
> ```
> 在 `backend/` 目录下执行。

---

## 文件结构

```
backend/
├── pom.xml                                     (修改: 加 spring-boot-starter-websocket)
├── src/main/java/app/clipflow/
│   ├── relay/
│   │   ├── RelayFrame.java                     (新增: WS 帧 POJO, Jackson)
│   │   ├── RelaySessionRegistry.java           (新增: 内存 session 注册表)
│   │   ├── RelayMessage.java                   (新增: JPA entity, relay_messages 表)
│   │   ├── RelayMessageRepository.java         (新增)
│   │   ├── OfflineQueueService.java            (新增: 存队列、投递、TTL)
│   │   └── RelayWebSocketHandler.java          (新增: TextWebSocketHandler 路由核心)
│   ├── filechunk/
│   │   ├── FileChunk.java                      (新增: JPA entity, file_chunks 表)
│   │   └── FileChunkRepository.java            (新增)
│   ├── push/
│   │   ├── PushNotificationService.java        (新增: interface)
│   │   ├── NoopPushNotificationService.java    (新增: 日志 stub 实现)
│   │   ├── PushTokenRequest.java               (新增: record DTO)
│   │   └── PushTokenController.java            (新增: PUT /api/v1/devices/{id}/push-token)
│   └── common/config/
│       ├── SecurityConfig.java                 (修改: 添加 /ws/relay permitAll)
│       ├── WebSocketConfig.java                (新增: 注册 handler + interceptor)
│       └── JwtHandshakeInterceptor.java        (新增: WS 握手 JWT 验证)
├── src/main/resources/db/migration/
│   ├── V4__add_device_push_token.sql           (新增)
│   ├── V5__create_relay_messages.sql           (新增)
│   └── V6__create_file_chunks.sql              (新增)
└── src/test/java/app/clipflow/
    ├── relay/
    │   ├── RelaySessionRegistryTest.java       (新增: 纯单元测试)
    │   ├── OfflineQueueServiceTest.java        (新增: @SpringBootTest H2)
    │   ├── RelayWebSocketHandlerTest.java      (新增: 单元测试 mock session)
    │   └── RelayIntegrationTest.java           (新增: RANDOM_PORT + StandardWebSocketClient)
    └── push/
        └── PushTokenControllerTest.java        (新增: MockMvc)
```

---

## Task 1: pom.xml + Flyway 迁移 V4/V5/V6 + Device 实体更新

**Files:**
- Modify: `backend/pom.xml`
- Modify: `backend/src/main/java/app/clipflow/device/Device.java`
- Create: `backend/src/main/resources/db/migration/V4__add_device_push_token.sql`
- Create: `backend/src/main/resources/db/migration/V5__create_relay_messages.sql`
- Create: `backend/src/main/resources/db/migration/V6__create_file_chunks.sql`

- [ ] **Step 1: 在 `pom.xml` 的 `<dependencies>` 中添加 websocket 依赖**

在已有 `spring-boot-starter-web` 之后插入：
```xml
    <dependency>
      <groupId>org.springframework.boot</groupId>
      <artifactId>spring-boot-starter-websocket</artifactId>
    </dependency>
```

- [ ] **Step 2: 创建 `V4__add_device_push_token.sql`**

```sql
ALTER TABLE devices ADD COLUMN push_token TEXT;
ALTER TABLE devices ADD COLUMN push_platform VARCHAR(20);
```

- [ ] **Step 3: 创建 `V5__create_relay_messages.sql`**

> ⚠️ 禁用 `DEFAULT gen_random_uuid()`（H2 不支持），ID 由 JPA `@GeneratedValue` 负责生成。

```sql
CREATE TABLE relay_messages (
    id          UUID    PRIMARY KEY,
    account_id  UUID    NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    to_device_id TEXT   NOT NULL,
    frame_json  TEXT    NOT NULL,
    expires_at  TIMESTAMP WITH TIME ZONE NOT NULL,
    created_at  TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_relay_messages_delivery ON relay_messages(to_device_id, expires_at);
```

- [ ] **Step 4: 创建 `V6__create_file_chunks.sql`**

```sql
CREATE TABLE file_chunks (
    id           UUID    PRIMARY KEY,
    transfer_id  TEXT    NOT NULL,
    account_id   UUID    NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    to_device_id TEXT    NOT NULL,
    chunk_index  INTEGER NOT NULL,
    chunk_data   TEXT    NOT NULL,
    expires_at   TIMESTAMP WITH TIME ZONE NOT NULL,
    created_at   TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_file_chunks_transfer ON file_chunks(transfer_id, chunk_index);
```

- [ ] **Step 5: 在 `Device.java` 末尾添加 pushToken / pushPlatform 字段**

在 `getCreatedAt()` 方法之后追加：
```java
    @Column(name = "push_token")
    private String pushToken;

    @Column(name = "push_platform")
    private String pushPlatform;

    public String getPushToken() { return pushToken; }
    public void setPushToken(String pushToken) { this.pushToken = pushToken; }
    public String getPushPlatform() { return pushPlatform; }
    public void setPushPlatform(String pushPlatform) { this.pushPlatform = pushPlatform; }
```

- [ ] **Step 6: 运行已有测试确认未破坏**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test 2>&1 | tail -10
```
Expected: `Tests run: 17, Failures: 0, Errors: 0, BUILD SUCCESS`

- [ ] **Step 7: Commit**

```bash
git add backend/pom.xml backend/src/main/java/app/clipflow/device/Device.java \
    backend/src/main/resources/db/migration/
git commit -m "feat(relay): add websocket dep, migrations V4-V6, device push token fields"
```

---

## Task 2: RelayFrame + RelaySessionRegistry + 单元测试

**Files:**
- Create: `backend/src/main/java/app/clipflow/relay/RelayFrame.java`
- Create: `backend/src/main/java/app/clipflow/relay/RelaySessionRegistry.java`
- Create: `backend/src/test/java/app/clipflow/relay/RelaySessionRegistryTest.java`

- [ ] **Step 1: 创建 `RelayFrame.java`**

```java
package app.clipflow.relay;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import java.util.List;

@JsonIgnoreProperties(ignoreUnknown = true)
public class RelayFrame {

    private String type;      // clip | file_notify | presence
    private String from;      // filled by server (not trusted from client)
    private List<String> to;  // empty = broadcast to all other devices
    private String payload;   // AES-GCM base64 ciphertext
    private String clipId;
    private long ts;

    public RelayFrame() {}

    public String getType() { return type; }
    public void setType(String type) { this.type = type; }
    public String getFrom() { return from; }
    public void setFrom(String from) { this.from = from; }
    public List<String> getTo() { return to; }
    public void setTo(List<String> to) { this.to = to; }
    public String getPayload() { return payload; }
    public void setPayload(String payload) { this.payload = payload; }
    public String getClipId() { return clipId; }
    public void setClipId(String clipId) { this.clipId = clipId; }
    public long getTs() { return ts; }
    public void setTs(long ts) { this.ts = ts; }

    public boolean isBroadcast() {
        return to == null || to.isEmpty();
    }
}
```

- [ ] **Step 2: 创建 `RelaySessionRegistry.java`**

```java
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
```

- [ ] **Step 3: 创建 `RelaySessionRegistryTest.java`**

```java
package app.clipflow.relay;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.Mockito;
import org.springframework.web.socket.WebSocketSession;

import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;

class RelaySessionRegistryTest {

    private RelaySessionRegistry registry;
    private WebSocketSession sessionA;
    private WebSocketSession sessionB;

    @BeforeEach
    void setUp() {
        registry = new RelaySessionRegistry();
        sessionA = Mockito.mock(WebSocketSession.class);
        sessionB = Mockito.mock(WebSocketSession.class);
    }

    @Test
    void register_thenGetSession_returnsSession() {
        registry.register("acc1", "devA", sessionA);
        Optional<WebSocketSession> result = registry.getSession("acc1", "devA");
        assertThat(result).contains(sessionA);
    }

    @Test
    void unregister_removesSession() {
        registry.register("acc1", "devA", sessionA);
        registry.unregister("acc1", "devA");
        assertThat(registry.getSession("acc1", "devA")).isEmpty();
    }

    @Test
    void getOtherSessions_excludesSelf() {
        registry.register("acc1", "devA", sessionA);
        registry.register("acc1", "devB", sessionB);
        List<WebSocketSession> others = registry.getOtherSessions("acc1", "devA");
        assertThat(others).containsExactly(sessionB);
        assertThat(others).doesNotContain(sessionA);
    }

    @Test
    void getOfflineDeviceIds_returnsOnlyOffline() {
        registry.register("acc1", "devA", sessionA);
        List<String> offline = registry.getOfflineDeviceIds("acc1", List.of("devA", "devB"));
        assertThat(offline).containsExactly("devB");
    }

    @Test
    void isOnline_returnsTrueWhenRegistered() {
        registry.register("acc1", "devA", sessionA);
        assertThat(registry.isOnline("acc1", "devA")).isTrue();
        assertThat(registry.isOnline("acc1", "devB")).isFalse();
    }
}
```

- [ ] **Step 4: 运行测试**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=RelaySessionRegistryTest 2>&1 | tail -8
```
Expected: `Tests run: 5, Failures: 0, Errors: 0`

- [ ] **Step 5: Commit**

```bash
git add backend/src/main/java/app/clipflow/relay/RelayFrame.java \
    backend/src/main/java/app/clipflow/relay/RelaySessionRegistry.java \
    backend/src/test/java/app/clipflow/relay/
git commit -m "feat(relay): add relay frame pojo and session registry"
```

---

## Task 3: JwtHandshakeInterceptor + WebSocketConfig + SecurityConfig 更新

**Files:**
- Create: `backend/src/main/java/app/clipflow/common/config/JwtHandshakeInterceptor.java`
- Create: `backend/src/main/java/app/clipflow/common/config/WebSocketConfig.java`
- Modify: `backend/src/main/java/app/clipflow/common/config/SecurityConfig.java`

> 无单独测试：握手拦截器的正确性在 Task 8 集成测试中验证。

- [ ] **Step 1: 创建 `JwtHandshakeInterceptor.java`**

```java
package app.clipflow.common.config;

import app.clipflow.security.JwtService;
import io.jsonwebtoken.Claims;
import org.springframework.http.server.ServerHttpRequest;
import org.springframework.http.server.ServerHttpResponse;
import org.springframework.http.server.ServletServerHttpRequest;
import org.springframework.stereotype.Component;
import org.springframework.web.socket.WebSocketHandler;
import org.springframework.web.socket.server.HandshakeInterceptor;

import java.util.Map;
import java.util.UUID;

@Component
public class JwtHandshakeInterceptor implements HandshakeInterceptor {

    private final JwtService jwtService;

    public JwtHandshakeInterceptor(JwtService jwtService) {
        this.jwtService = jwtService;
    }

    @Override
    public boolean beforeHandshake(ServerHttpRequest request, ServerHttpResponse response,
                                   WebSocketHandler wsHandler,
                                   Map<String, Object> attributes) {
        String token = extractToken(request);
        if (token == null || !jwtService.isValid(token)) {
            return false;
        }
        Claims claims = jwtService.parse(token);
        UUID accountId = UUID.fromString(claims.getSubject());
        boolean isPro = Boolean.TRUE.equals(claims.get("pro", Boolean.class));

        String deviceId = extractQueryParam(request, "deviceId");
        if (deviceId == null || deviceId.isBlank()) {
            return false;
        }

        attributes.put("accountId", accountId.toString());
        attributes.put("isPro", isPro);
        attributes.put("deviceId", deviceId);
        return true;
    }

    @Override
    public void afterHandshake(ServerHttpRequest request, ServerHttpResponse response,
                               WebSocketHandler wsHandler, Exception exception) {}

    private String extractToken(ServerHttpRequest request) {
        // Try Authorization: Bearer <token> header
        String authHeader = request.getHeaders().getFirst("Authorization");
        if (authHeader != null && authHeader.startsWith("Bearer ")) {
            return authHeader.substring(7);
        }
        // Fallback: ?token=<jwt> query param (for browsers/clients that can't set headers)
        return extractQueryParam(request, "token");
    }

    private String extractQueryParam(ServerHttpRequest request, String param) {
        if (!(request instanceof ServletServerHttpRequest servletRequest)) return null;
        return servletRequest.getServletRequest().getParameter(param);
    }
}
```

- [ ] **Step 2: 创建 `WebSocketConfig.java`**

```java
package app.clipflow.common.config;

import app.clipflow.relay.RelayWebSocketHandler;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.socket.config.annotation.EnableWebSocket;
import org.springframework.web.socket.config.annotation.WebSocketConfigurer;
import org.springframework.web.socket.config.annotation.WebSocketHandlerRegistry;

@Configuration
@EnableWebSocket
public class WebSocketConfig implements WebSocketConfigurer {

    private final RelayWebSocketHandler relayHandler;
    private final JwtHandshakeInterceptor jwtInterceptor;

    public WebSocketConfig(RelayWebSocketHandler relayHandler,
                           JwtHandshakeInterceptor jwtInterceptor) {
        this.relayHandler = relayHandler;
        this.jwtInterceptor = jwtInterceptor;
    }

    @Override
    public void registerWebSocketHandlers(WebSocketHandlerRegistry registry) {
        registry.addHandler(relayHandler, "/ws/relay")
                .addInterceptors(jwtInterceptor)
                .setAllowedOrigins("*");
    }
}
```

- [ ] **Step 3: 修改 `SecurityConfig.java`，添加 `/ws/relay` permitAll**

读取现有文件，找到 `.requestMatchers("/api/v1/auth/**").permitAll()` 这一行，在它**之前**插入：

```java
                        .requestMatchers("/ws/relay").permitAll()
```

修改后 `.authorizeHttpRequests` 块应如下：
```java
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers("/ws/relay").permitAll()
                        .requestMatchers("/api/v1/auth/**").permitAll()
                        .anyRequest().authenticated()
                )
```

- [ ] **Step 4: 运行已有测试，确认 SecurityConfig 变更不破坏**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=AuthControllerTest 2>&1 | tail -8
```
Expected: `Tests run: 6, Failures: 0, Errors: 0`

- [ ] **Step 5: Commit**

```bash
git add backend/src/main/java/app/clipflow/common/config/
git commit -m "feat(relay): add jwt handshake interceptor and websocket config"
```

---

## Task 4: RelayMessage entity + OfflineQueueService + 集成测试

**Files:**
- Create: `backend/src/main/java/app/clipflow/relay/RelayMessage.java`
- Create: `backend/src/main/java/app/clipflow/relay/RelayMessageRepository.java`
- Create: `backend/src/main/java/app/clipflow/relay/OfflineQueueService.java`
- Create: `backend/src/test/java/app/clipflow/relay/OfflineQueueServiceTest.java`

- [ ] **Step 1: 创建 `RelayMessage.java`**

```java
package app.clipflow.relay;

import jakarta.persistence.*;
import java.time.OffsetDateTime;
import java.util.UUID;

@Entity
@Table(name = "relay_messages")
public class RelayMessage {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "account_id", nullable = false)
    private UUID accountId;

    @Column(name = "to_device_id", nullable = false)
    private String toDeviceId;

    @Column(name = "frame_json", nullable = false, length = 1048576)
    private String frameJson;

    @Column(name = "expires_at", nullable = false)
    private OffsetDateTime expiresAt;

    @Column(name = "created_at", nullable = false)
    private OffsetDateTime createdAt = OffsetDateTime.now();

    public UUID getId() { return id; }
    public UUID getAccountId() { return accountId; }
    public void setAccountId(UUID accountId) { this.accountId = accountId; }
    public String getToDeviceId() { return toDeviceId; }
    public void setToDeviceId(String toDeviceId) { this.toDeviceId = toDeviceId; }
    public String getFrameJson() { return frameJson; }
    public void setFrameJson(String frameJson) { this.frameJson = frameJson; }
    public OffsetDateTime getExpiresAt() { return expiresAt; }
    public void setExpiresAt(OffsetDateTime expiresAt) { this.expiresAt = expiresAt; }
    public OffsetDateTime getCreatedAt() { return createdAt; }
}
```

- [ ] **Step 2: 创建 `RelayMessageRepository.java`**

```java
package app.clipflow.relay;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.transaction.annotation.Transactional;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

public interface RelayMessageRepository extends JpaRepository<RelayMessage, UUID> {

    List<RelayMessage> findByToDeviceIdAndExpiresAtAfterOrderByCreatedAtAsc(
            String toDeviceId, OffsetDateTime now);

    @Transactional
    @Modifying
    @Query("DELETE FROM RelayMessage m WHERE m.expiresAt <= :now")
    int deleteExpired(OffsetDateTime now);
}
```

- [ ] **Step 3: 创建 `OfflineQueueService.java`**

```java
package app.clipflow.relay;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;

import java.io.IOException;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

@Service
public class OfflineQueueService {

    private static final Logger log = LoggerFactory.getLogger(OfflineQueueService.class);

    private static final long FREE_TTL_HOURS  = 24;
    private static final long PRO_TTL_HOURS   = 7 * 24;

    private final RelayMessageRepository repo;
    private final ObjectMapper mapper;

    public OfflineQueueService(RelayMessageRepository repo, ObjectMapper mapper) {
        this.repo = repo;
        this.mapper = mapper;
    }

    public void enqueue(UUID accountId, String toDeviceId, RelayFrame frame, boolean isPro) {
        String json;
        try {
            json = mapper.writeValueAsString(frame);
        } catch (JsonProcessingException e) {
            log.error("Failed to serialize frame for offline queue", e);
            return;
        }
        OffsetDateTime expiresAt = OffsetDateTime.now()
                .plusHours(isPro ? PRO_TTL_HOURS : FREE_TTL_HOURS);

        RelayMessage msg = new RelayMessage();
        msg.setAccountId(accountId);
        msg.setToDeviceId(toDeviceId);
        msg.setFrameJson(json);
        msg.setExpiresAt(expiresAt);
        repo.save(msg);
    }

    /** Called when a device reconnects — delivers all pending messages in order. */
    public void deliverPending(String deviceId, WebSocketSession session) {
        List<RelayMessage> pending = repo.findByToDeviceIdAndExpiresAtAfterOrderByCreatedAtAsc(
                deviceId, OffsetDateTime.now());
        for (RelayMessage msg : pending) {
            try {
                session.sendMessage(new TextMessage(msg.getFrameJson()));
                repo.delete(msg);
            } catch (IOException e) {
                log.warn("Failed to deliver queued message {} to device {}", msg.getId(), deviceId);
                break; // stop delivery if session goes bad
            }
        }
    }
}
```

- [ ] **Step 4: 先写失败测试**

创建 `backend/src/test/java/app/clipflow/relay/OfflineQueueServiceTest.java`：
```java
package app.clipflow.relay;

import app.clipflow.account.AccountService;
import app.clipflow.account.RegisterRequest;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;

import java.io.IOException;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

@SpringBootTest
@ActiveProfiles("test")
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_EACH_TEST_METHOD)
class OfflineQueueServiceTest {

    @Autowired OfflineQueueService queueService;
    @Autowired RelayMessageRepository relayMessageRepo;
    @Autowired AccountService accountService;
    @Autowired ObjectMapper mapper;

    private UUID accountId;

    @BeforeEach
    void setUp() {
        String token = accountService.register(new RegisterRequest("queue@test.com", "secret123")).token();
        // Extract accountId from DB (simplest approach)
        accountId = accountService.findByEmail("queue@test.com").getId();
    }

    @Test
    void enqueue_savesMessageToDb() {
        RelayFrame frame = new RelayFrame();
        frame.setType("clip");
        frame.setFrom("deviceA");
        frame.setTo(List.of("deviceB"));
        frame.setPayload("encrypted==");
        frame.setClipId("clip-1");
        frame.setTs(1000L);

        queueService.enqueue(accountId, "deviceB", frame, false);

        List<RelayMessage> messages = relayMessageRepo.findAll();
        assertThat(messages).hasSize(1);
        assertThat(messages.get(0).getToDeviceId()).isEqualTo("deviceB");
        assertThat(messages.get(0).getFrameJson()).contains("clip-1");
    }

    @Test
    void deliverPending_sendsAndDeletesMessages() throws IOException {
        RelayFrame frame = new RelayFrame();
        frame.setType("clip");
        frame.setFrom("deviceA");
        frame.setTo(List.of("deviceB"));
        frame.setPayload("ciphertext==");
        frame.setClipId("clip-deliver");
        frame.setTs(2000L);

        queueService.enqueue(accountId, "deviceB", frame, false);
        assertThat(relayMessageRepo.findAll()).hasSize(1);

        WebSocketSession mockSession = mock(WebSocketSession.class);
        when(mockSession.isOpen()).thenReturn(true);
        queueService.deliverPending("deviceB", mockSession);

        ArgumentCaptor<TextMessage> captor = ArgumentCaptor.forClass(TextMessage.class);
        verify(mockSession).sendMessage(captor.capture());
        assertThat(captor.getValue().getPayload()).contains("clip-deliver");
        assertThat(relayMessageRepo.findAll()).isEmpty();
    }

    @Test
    void enqueue_freeAccount_expires24h() {
        RelayFrame frame = new RelayFrame();
        frame.setType("clip");
        frame.setFrom("deviceA");
        frame.setPayload("x");

        queueService.enqueue(accountId, "deviceB", frame, false);

        RelayMessage msg = relayMessageRepo.findAll().get(0);
        assertThat(msg.getExpiresAt()).isAfter(java.time.OffsetDateTime.now().plusHours(23));
        assertThat(msg.getExpiresAt()).isBefore(java.time.OffsetDateTime.now().plusHours(25));
    }
}
```

> **注意：** 上面测试用到了 `accountService.findByEmail(email)` 方法，需要在 `AccountService` 中新增该方法。

- [ ] **Step 5: 在 `AccountService.java` 末尾追加 `findByEmail` 方法**

```java
    public app.clipflow.account.Account findByEmail(String email) {
        return repo.findByEmail(email.toLowerCase().strip())
                .orElseThrow(() -> new app.clipflow.common.ApiException(
                        org.springframework.http.HttpStatus.NOT_FOUND,
                        "account_not_found", "Account not found"));
    }
```

- [ ] **Step 6: 运行测试**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=OfflineQueueServiceTest 2>&1 | tail -15
```
Expected: `Tests run: 3, Failures: 0, Errors: 0`

- [ ] **Step 7: Commit**

```bash
git add backend/src/main/java/app/clipflow/relay/RelayMessage.java \
    backend/src/main/java/app/clipflow/relay/RelayMessageRepository.java \
    backend/src/main/java/app/clipflow/relay/OfflineQueueService.java \
    backend/src/main/java/app/clipflow/account/AccountService.java \
    backend/src/test/java/app/clipflow/relay/OfflineQueueServiceTest.java
git commit -m "feat(relay): add offline queue service and relay message entity"
```

---

## Task 5: RelayWebSocketHandler（路由核心）+ 单元测试

**Files:**
- Create: `backend/src/main/java/app/clipflow/relay/RelayWebSocketHandler.java`
- Create: `backend/src/test/java/app/clipflow/relay/RelayWebSocketHandlerTest.java`

- [ ] **Step 1: 先写失败测试**

创建 `backend/src/test/java/app/clipflow/relay/RelayWebSocketHandlerTest.java`：
```java
package app.clipflow.relay;

import app.clipflow.push.NoopPushNotificationService;
import app.clipflow.push.PushNotificationService;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;

import java.io.IOException;
import java.net.URI;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

class RelayWebSocketHandlerTest {

    private RelayWebSocketHandler handler;
    private RelaySessionRegistry registry;
    private OfflineQueueService queueService;
    private PushNotificationService pushService;
    private ObjectMapper mapper;

    private WebSocketSession mockSession(String accountId, String deviceId, boolean isPro) throws Exception {
        WebSocketSession session = mock(WebSocketSession.class);
        Map<String, Object> attrs = new HashMap<>();
        attrs.put("accountId", accountId);
        attrs.put("deviceId", deviceId);
        attrs.put("isPro", isPro);
        when(session.getAttributes()).thenReturn(attrs);
        when(session.isOpen()).thenReturn(true);
        when(session.getId()).thenReturn(deviceId);
        when(session.getUri()).thenReturn(new URI("/ws/relay?deviceId=" + deviceId));
        return session;
    }

    @BeforeEach
    void setUp() {
        mapper = new ObjectMapper();
        registry = new RelaySessionRegistry();
        queueService = mock(OfflineQueueService.class);
        pushService = mock(PushNotificationService.class);
        handler = new RelayWebSocketHandler(registry, queueService, pushService, mapper);
    }

    @Test
    void onConnect_registersSessionAndDeliversPending() throws Exception {
        WebSocketSession session = mockSession("acc1", "devA", false);
        handler.afterConnectionEstablished(session);
        assertThat(registry.isOnline("acc1", "devA")).isTrue();
        verify(queueService).deliverPending("devA", session);
    }

    @Test
    void onDisconnect_unregistersSession() throws Exception {
        WebSocketSession session = mockSession("acc1", "devA", false);
        handler.afterConnectionEstablished(session);
        handler.afterConnectionClosed(session, null);
        assertThat(registry.isOnline("acc1", "devA")).isFalse();
    }

    @Test
    void sendFrame_toOnlineDevice_routesDirectly() throws Exception {
        WebSocketSession sender = mockSession("acc1", "devA", false);
        WebSocketSession receiver = mockSession("acc1", "devB", false);
        handler.afterConnectionEstablished(sender);
        handler.afterConnectionEstablished(receiver);

        String frameJson = """
            {"type":"clip","to":["devB"],"payload":"hello==","clipId":"c1","ts":0}
            """;
        handler.handleTextMessage(sender, new TextMessage(frameJson.trim()));

        ArgumentCaptor<TextMessage> captor = ArgumentCaptor.forClass(TextMessage.class);
        verify(receiver).sendMessage(captor.capture());
        assertThat(captor.getValue().getPayload()).contains("hello==");
        // from should be overwritten to sender's deviceId
        assertThat(captor.getValue().getPayload()).contains("devA");
    }

    @Test
    void sendFrame_toOfflineDevice_enqueuesMessage() throws Exception {
        WebSocketSession sender = mockSession("acc1", "devA", false);
        handler.afterConnectionEstablished(sender);

        String frameJson = """
            {"type":"clip","to":["devB"],"payload":"hello==","clipId":"c2","ts":0}
            """;
        handler.handleTextMessage(sender, new TextMessage(frameJson.trim()));

        verify(queueService).enqueue(
            eq(UUID.fromString("acc1")), eq("devB"), any(RelayFrame.class), eq(false));
        verify(pushService).sendPush("acc1", "devB", "clip");
    }

    @Test
    void sendFrame_broadcast_toAllOtherDevices() throws Exception {
        WebSocketSession sender = mockSession("acc1", "devA", false);
        WebSocketSession b = mockSession("acc1", "devB", false);
        WebSocketSession c = mockSession("acc1", "devC", false);
        handler.afterConnectionEstablished(sender);
        handler.afterConnectionEstablished(b);
        handler.afterConnectionEstablished(c);

        String frameJson = """
            {"type":"presence","to":[],"payload":"","ts":0}
            """;
        handler.handleTextMessage(sender, new TextMessage(frameJson.trim()));

        verify(b).sendMessage(any());
        verify(c).sendMessage(any());
        verify(sender, never()).sendMessage(any());
    }

    @Test
    void sendFrame_fileNotify_freeAccount_rejected() throws Exception {
        WebSocketSession sender = mockSession("acc1", "devA", false);
        WebSocketSession receiver = mockSession("acc1", "devB", false);
        handler.afterConnectionEstablished(sender);
        handler.afterConnectionEstablished(receiver);

        String frameJson = """
            {"type":"file_notify","to":["devB"],"payload":"metadata==","ts":0}
            """;
        handler.handleTextMessage(sender, new TextMessage(frameJson.trim()));

        // free account cannot relay file_notify — receiver should NOT get message
        verify(receiver, never()).sendMessage(any());
        verify(queueService, never()).enqueue(any(), any(), any(), anyBoolean());
    }

    @Test
    void sendFrame_payloadTooLarge_freeAccount_rejected() throws Exception {
        WebSocketSession sender = mockSession("acc1", "devA", false);
        WebSocketSession receiver = mockSession("acc1", "devB", false);
        handler.afterConnectionEstablished(sender);
        handler.afterConnectionEstablished(receiver);

        // 6 MB payload (exceeds free 5 MB limit)
        String bigPayload = "x".repeat(6 * 1024 * 1024);
        String frameJson = """
            {"type":"clip","to":["devB"],"payload":"%s","ts":0}
            """.formatted(bigPayload);
        handler.handleTextMessage(sender, new TextMessage(frameJson.trim()));

        verify(receiver, never()).sendMessage(any());
    }
}
```

- [ ] **Step 2: 运行测试确认编译失败**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=RelayWebSocketHandlerTest 2>&1 | tail -8
```
Expected: `COMPILATION ERROR`（RelayWebSocketHandler / PushNotificationService 不存在）

- [ ] **Step 3: 创建 `PushNotificationService` 接口（临时占位，Task 6 会完善）**

先创建接口让测试能编译：

创建 `backend/src/main/java/app/clipflow/push/PushNotificationService.java`：
```java
package app.clipflow.push;

public interface PushNotificationService {
    void sendPush(String accountId, String deviceId, String messageType);
}
```

创建 `backend/src/main/java/app/clipflow/push/NoopPushNotificationService.java`：
```java
package app.clipflow.push;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

@Service
public class NoopPushNotificationService implements PushNotificationService {

    private static final Logger log = LoggerFactory.getLogger(NoopPushNotificationService.class);

    @Override
    public void sendPush(String accountId, String deviceId, String messageType) {
        log.info("[push-stub] account={} device={} type={}", accountId, deviceId, messageType);
    }
}
```

- [ ] **Step 4: 创建 `RelayWebSocketHandler.java`**

```java
package app.clipflow.relay;

import app.clipflow.push.PushNotificationService;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.handler.TextWebSocketHandler;

import java.io.IOException;
import java.util.List;
import java.util.UUID;

@Component
public class RelayWebSocketHandler extends TextWebSocketHandler {

    private static final Logger log = LoggerFactory.getLogger(RelayWebSocketHandler.class);

    private static final long FREE_MAX_PAYLOAD_BYTES = 5L * 1024 * 1024;   // 5 MB
    private static final long PRO_MAX_PAYLOAD_BYTES  = 500L * 1024 * 1024; // 500 MB

    private final RelaySessionRegistry registry;
    private final OfflineQueueService offlineQueue;
    private final PushNotificationService pushService;
    private final ObjectMapper mapper;

    public RelayWebSocketHandler(RelaySessionRegistry registry,
                                  OfflineQueueService offlineQueue,
                                  PushNotificationService pushService,
                                  ObjectMapper mapper) {
        this.registry = registry;
        this.offlineQueue = offlineQueue;
        this.pushService = pushService;
        this.mapper = mapper;
    }

    @Override
    public void afterConnectionEstablished(WebSocketSession session) {
        String accountId = attr(session, "accountId");
        String deviceId  = attr(session, "deviceId");
        registry.register(accountId, deviceId, session);
        offlineQueue.deliverPending(deviceId, session);
        log.debug("WS connected: account={} device={}", accountId, deviceId);
    }

    @Override
    protected void handleTextMessage(WebSocketSession session, TextMessage message) {
        String accountId = attr(session, "accountId");
        String deviceId  = attr(session, "deviceId");
        boolean isPro    = Boolean.TRUE.equals(session.getAttributes().get("isPro"));

        RelayFrame frame;
        try {
            frame = mapper.readValue(message.getPayload(), RelayFrame.class);
        } catch (Exception e) {
            log.warn("Invalid frame from device {}: {}", deviceId, e.getMessage());
            return;
        }

        // Server overrides from + ts — client cannot spoof these
        frame.setFrom(deviceId);
        frame.setTs(System.currentTimeMillis() / 1000);

        // Quota: free accounts cannot relay file_notify (file relay is Pro-only)
        if ("file_notify".equals(frame.getType()) && !isPro) {
            log.warn("Free account {} tried to send file_notify — rejected", accountId);
            return;
        }

        // Quota: payload size check
        long maxBytes = isPro ? PRO_MAX_PAYLOAD_BYTES : FREE_MAX_PAYLOAD_BYTES;
        String payload = frame.getPayload() == null ? "" : frame.getPayload();
        if (payload.length() > maxBytes) {
            log.warn("Payload too large from device {} ({} bytes, limit {})", deviceId, payload.length(), maxBytes);
            return;
        }

        // Determine targets
        List<String> targets;
        if (frame.isBroadcast()) {
            // Broadcast: send to all other sessions, queue for offline devices not in registry
            List<WebSocketSession> onlineSessions = registry.getOtherSessions(accountId, deviceId);
            sendToSessions(onlineSessions, frame);
            // Note: for broadcast we don't queue to unknown offline devices (no device list)
            return;
        } else {
            targets = frame.getTo();
        }

        // Unicast/multicast: route each target
        for (String targetId : targets) {
            registry.getSession(accountId, targetId).ifPresentOrElse(
                targetSession -> sendToSession(targetSession, frame),
                () -> {
                    // Offline: queue and push
                    offlineQueue.enqueue(UUID.fromString(accountId), targetId, frame, isPro);
                    pushService.sendPush(accountId, targetId, frame.getType());
                }
            );
        }
    }

    @Override
    public void afterConnectionClosed(WebSocketSession session, CloseStatus status) {
        String accountId = attr(session, "accountId");
        String deviceId  = attr(session, "deviceId");
        registry.unregister(accountId, deviceId);
        log.debug("WS disconnected: account={} device={}", accountId, deviceId);
    }

    private void sendToSessions(List<WebSocketSession> sessions, RelayFrame frame) {
        sessions.forEach(s -> sendToSession(s, frame));
    }

    private void sendToSession(WebSocketSession session, RelayFrame frame) {
        try {
            String json = mapper.writeValueAsString(frame);
            session.sendMessage(new TextMessage(json));
        } catch (IOException e) {
            log.warn("Failed to send to session {}: {}", session.getId(), e.getMessage());
        }
    }

    private String attr(WebSocketSession session, String key) {
        Object val = session.getAttributes().get(key);
        return val == null ? "" : val.toString();
    }
}
```

- [ ] **Step 5: 运行测试**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=RelayWebSocketHandlerTest 2>&1 | tail -15
```
Expected: `Tests run: 6, Failures: 0, Errors: 0`

- [ ] **Step 6: Commit**

```bash
git add backend/src/main/java/app/clipflow/relay/RelayWebSocketHandler.java \
    backend/src/main/java/app/clipflow/push/ \
    backend/src/test/java/app/clipflow/relay/RelayWebSocketHandlerTest.java
git commit -m "feat(relay): add websocket handler with routing, quota enforcement, offline queue"
```

---

## Task 6: PushTokenController + 测试

**Files:**
- Create: `backend/src/main/java/app/clipflow/push/PushTokenRequest.java`
- Create: `backend/src/main/java/app/clipflow/push/PushTokenController.java`
- Create: `backend/src/test/java/app/clipflow/push/PushTokenControllerTest.java`

- [ ] **Step 1: 先写失败测试**

创建 `backend/src/test/java/app/clipflow/push/PushTokenControllerTest.java`：
```java
package app.clipflow.push;

import app.clipflow.account.AccountService;
import app.clipflow.account.RegisterRequest;
import app.clipflow.device.DeviceRepository;
import app.clipflow.device.DeviceRequest;
import app.clipflow.device.DeviceService;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_EACH_TEST_METHOD)
class PushTokenControllerTest {

    @Autowired MockMvc mockMvc;
    @Autowired ObjectMapper mapper;
    @Autowired AccountService accountService;
    @Autowired DeviceService deviceService;
    @Autowired DeviceRepository deviceRepository;

    private String token;
    private UUID deviceId;

    @BeforeEach
    void setUp() {
        token = accountService.register(new RegisterRequest("push@test.com", "secret123")).token();
        UUID accountId = accountService.findByEmail("push@test.com").getId();
        app.clipflow.device.Device device = deviceService.register(accountId,
                new DeviceRequest("My iPhone", "ios", null));
        deviceId = device.getId();
    }

    @Test
    void putPushToken_savesTokenOnDevice() throws Exception {
        var body = Map.of("token", "fcm-token-abc123", "platform", "fcm");
        mockMvc.perform(put("/api/v1/devices/" + deviceId + "/push-token")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isOk());

        app.clipflow.device.Device updated = deviceRepository.findById(deviceId).orElseThrow();
        assertThat(updated.getPushToken()).isEqualTo("fcm-token-abc123");
        assertThat(updated.getPushPlatform()).isEqualTo("fcm");
    }

    @Test
    void putPushToken_withoutAuth_returns403() throws Exception {
        var body = Map.of("token", "tok", "platform", "apns");
        mockMvc.perform(put("/api/v1/devices/" + deviceId + "/push-token")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isForbidden());
    }

    @Test
    void putPushToken_wrongDevice_returns404() throws Exception {
        var body = Map.of("token", "tok", "platform", "apns");
        mockMvc.perform(put("/api/v1/devices/" + UUID.randomUUID() + "/push-token")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isNotFound());
    }
}
```

- [ ] **Step 2: 创建 `PushTokenRequest.java`**

```java
package app.clipflow.push;

import jakarta.validation.constraints.NotBlank;

public record PushTokenRequest(
        @NotBlank String token,
        @NotBlank String platform  // "fcm" | "apns"
) {}
```

- [ ] **Step 3: 创建 `PushTokenController.java`**

```java
package app.clipflow.push;

import app.clipflow.common.ApiException;
import app.clipflow.device.Device;
import app.clipflow.device.DeviceRepository;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/devices")
public class PushTokenController {

    private final DeviceRepository deviceRepository;

    public PushTokenController(DeviceRepository deviceRepository) {
        this.deviceRepository = deviceRepository;
    }

    @PutMapping("/{deviceId}/push-token")
    public void putPushToken(@AuthenticationPrincipal UUID accountId,
                              @PathVariable UUID deviceId,
                              @Valid @RequestBody PushTokenRequest req) {
        Device device = deviceRepository.findByIdAndAccountId(deviceId, accountId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "device_not_found", "Device not found"));
        device.setPushToken(req.token());
        device.setPushPlatform(req.platform());
        deviceRepository.save(device);
    }
}
```

- [ ] **Step 4: 运行测试**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=PushTokenControllerTest 2>&1 | tail -15
```
Expected: `Tests run: 3, Failures: 0, Errors: 0`

- [ ] **Step 5: Commit**

```bash
git add backend/src/main/java/app/clipflow/push/PushTokenRequest.java \
    backend/src/main/java/app/clipflow/push/PushTokenController.java \
    backend/src/test/java/app/clipflow/push/
git commit -m "feat(relay): add push token registration endpoint"
```

---

## Task 7: FileChunk entity + ExpiredMessageCleaner

**Files:**
- Create: `backend/src/main/java/app/clipflow/filechunk/FileChunk.java`
- Create: `backend/src/main/java/app/clipflow/filechunk/FileChunkRepository.java`
- Create: `backend/src/main/java/app/clipflow/relay/ExpiredMessageCleaner.java`

> 无独立测试。FileChunk 实体通过 Flyway schema validation 间接验证；过期清理通过日志确认。

- [ ] **Step 1: 创建 `FileChunk.java`**

```java
package app.clipflow.filechunk;

import jakarta.persistence.*;
import java.time.OffsetDateTime;
import java.util.UUID;

@Entity
@Table(name = "file_chunks")
public class FileChunk {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "transfer_id", nullable = false)
    private String transferId;

    @Column(name = "account_id", nullable = false)
    private UUID accountId;

    @Column(name = "to_device_id", nullable = false)
    private String toDeviceId;

    @Column(name = "chunk_index", nullable = false)
    private int chunkIndex;

    @Column(name = "chunk_data", nullable = false, length = 1048576)
    private String chunkData;

    @Column(name = "expires_at", nullable = false)
    private OffsetDateTime expiresAt;

    @Column(name = "created_at", nullable = false)
    private OffsetDateTime createdAt = OffsetDateTime.now();

    public UUID getId() { return id; }
    public String getTransferId() { return transferId; }
    public void setTransferId(String transferId) { this.transferId = transferId; }
    public UUID getAccountId() { return accountId; }
    public void setAccountId(UUID accountId) { this.accountId = accountId; }
    public String getToDeviceId() { return toDeviceId; }
    public void setToDeviceId(String toDeviceId) { this.toDeviceId = toDeviceId; }
    public int getChunkIndex() { return chunkIndex; }
    public void setChunkIndex(int chunkIndex) { this.chunkIndex = chunkIndex; }
    public String getChunkData() { return chunkData; }
    public void setChunkData(String chunkData) { this.chunkData = chunkData; }
    public OffsetDateTime getExpiresAt() { return expiresAt; }
    public void setExpiresAt(OffsetDateTime expiresAt) { this.expiresAt = expiresAt; }
    public OffsetDateTime getCreatedAt() { return createdAt; }
}
```

- [ ] **Step 2: 创建 `FileChunkRepository.java`**

```java
package app.clipflow.filechunk;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.transaction.annotation.Transactional;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

public interface FileChunkRepository extends JpaRepository<FileChunk, UUID> {

    List<FileChunk> findByTransferIdAndToDeviceIdOrderByChunkIndexAsc(
            String transferId, String toDeviceId);

    @Transactional
    @Modifying
    @Query("DELETE FROM FileChunk c WHERE c.expiresAt <= :now")
    int deleteExpired(OffsetDateTime now);
}
```

- [ ] **Step 3: 创建 `ExpiredMessageCleaner.java`**

在 ClipflowApplication 上需要 `@EnableScheduling`——先在 Application 类添加该注解。

读取 `ClipflowApplication.java`，在 `@SpringBootApplication` 注解同行前追加：
```java
import org.springframework.scheduling.annotation.EnableScheduling;
```
并在类级别添加 `@EnableScheduling`：
```java
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
@EnableScheduling
public class ClipflowApplication {
```

然后创建 `backend/src/main/java/app/clipflow/relay/ExpiredMessageCleaner.java`：
```java
package app.clipflow.relay;

import app.clipflow.filechunk.FileChunkRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.OffsetDateTime;

@Component
public class ExpiredMessageCleaner {

    private static final Logger log = LoggerFactory.getLogger(ExpiredMessageCleaner.class);

    private final RelayMessageRepository relayMessageRepo;
    private final FileChunkRepository fileChunkRepo;

    public ExpiredMessageCleaner(RelayMessageRepository relayMessageRepo,
                                  FileChunkRepository fileChunkRepo) {
        this.relayMessageRepo = relayMessageRepo;
        this.fileChunkRepo = fileChunkRepo;
    }

    @Scheduled(fixedRate = 3_600_000) // every hour
    public void cleanExpired() {
        OffsetDateTime now = OffsetDateTime.now();
        int msgs = relayMessageRepo.deleteExpired(now);
        int chunks = fileChunkRepo.deleteExpired(now);
        if (msgs > 0 || chunks > 0) {
            log.info("Cleaned expired: {} relay messages, {} file chunks", msgs, chunks);
        }
    }
}
```

- [ ] **Step 4: 运行全量测试确认 schema 验证通过**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test 2>&1 | tail -10
```
Expected: `BUILD SUCCESS`（所有测试通过，Flyway schema 验证 V4/V5/V6 正确）

- [ ] **Step 5: Commit**

```bash
git add backend/src/main/java/app/clipflow/filechunk/ \
    backend/src/main/java/app/clipflow/relay/ExpiredMessageCleaner.java \
    backend/src/main/java/app/clipflow/ClipflowApplication.java
git commit -m "feat(relay): add file chunk entity and expired message cleaner"
```

---

## Task 8: WebSocket 集成测试 + 全量测试套件

**Files:**
- Create: `backend/src/test/java/app/clipflow/relay/RelayIntegrationTest.java`

- [ ] **Step 1: 创建 `RelayIntegrationTest.java`**

```java
package app.clipflow.relay;

import app.clipflow.account.AccountService;
import app.clipflow.account.RegisterRequest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.http.HttpHeaders;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketHttpHeaders;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import org.springframework.web.socket.handler.TextWebSocketHandler;

import java.net.URI;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
class RelayIntegrationTest {

    @LocalServerPort
    int port;

    @Autowired
    AccountService accountService;

    private WebSocketSession connect(String token, String deviceId,
                                     TextWebSocketHandler handler) throws Exception {
        StandardWebSocketClient client = new StandardWebSocketClient();
        WebSocketHttpHeaders headers = new WebSocketHttpHeaders();
        headers.set(HttpHeaders.AUTHORIZATION, "Bearer " + token);
        URI uri = URI.create("ws://localhost:" + port + "/ws/relay?deviceId=" + deviceId);
        return client.execute(handler, headers, uri).get(5, TimeUnit.SECONDS);
    }

    @Test
    void twoConnectedDevices_frameRoutedDirectly() throws Exception {
        String token = accountService.register(
                new RegisterRequest("relay-it@test.com", "secret123")).token();

        AtomicReference<String> received = new AtomicReference<>();
        CompletableFuture<Void> future = new CompletableFuture<>();

        TextWebSocketHandler receiverHandler = new TextWebSocketHandler() {
            @Override
            protected void handleTextMessage(WebSocketSession s, TextMessage msg) {
                received.set(msg.getPayload());
                future.complete(null);
            }
        };

        WebSocketSession sessionB = connect(token, "devB-it", receiverHandler);
        WebSocketSession sessionA = connect(token, "devA-it", new TextWebSocketHandler() {});

        String frame = """
                {"type":"clip","to":["devB-it"],"payload":"integration-test==","clipId":"it-1","ts":0}
                """.trim();
        sessionA.sendMessage(new TextMessage(frame));

        future.get(5, TimeUnit.SECONDS);

        assertThat(received.get()).contains("integration-test==");
        assertThat(received.get()).contains("devA-it"); // from overwritten by server

        sessionA.close();
        sessionB.close();
    }

    @Test
    void connectWithInvalidToken_rejected() throws Exception {
        StandardWebSocketClient client = new StandardWebSocketClient();
        WebSocketHttpHeaders headers = new WebSocketHttpHeaders();
        headers.set(HttpHeaders.AUTHORIZATION, "Bearer invalid-token");
        URI uri = URI.create("ws://localhost:" + port + "/ws/relay?deviceId=devX");

        try {
            client.execute(new TextWebSocketHandler() {}, headers, uri).get(3, TimeUnit.SECONDS);
            // If we get here, connection was established — that's a failure
            assertThat(false).as("Should have been rejected").isTrue();
        } catch (Exception e) {
            // Expected: connection refused / 403
            assertThat(e.getMessage()).isNotNull();
        }
    }

    @Test
    void offlineDevice_messageQueued_deliveredOnConnect() throws Exception {
        String token = accountService.register(
                new RegisterRequest("relay-queue@test.com", "secret123")).token();

        // Only connect sender (devA) — devB is offline
        WebSocketSession sessionA = connect(token, "devA-q", new TextWebSocketHandler() {});

        String frame = """
                {"type":"clip","to":["devB-q"],"payload":"queued-payload==","clipId":"q-1","ts":0}
                """.trim();
        sessionA.sendMessage(new TextMessage(frame));

        // Give server time to process
        Thread.sleep(200);

        // Now connect devB — should receive queued message
        AtomicReference<String> received = new AtomicReference<>();
        CompletableFuture<Void> future = new CompletableFuture<>();
        WebSocketSession sessionB = connect(token, "devB-q", new TextWebSocketHandler() {
            @Override
            protected void handleTextMessage(WebSocketSession s, TextMessage msg) {
                received.set(msg.getPayload());
                future.complete(null);
            }
        });

        future.get(5, TimeUnit.SECONDS);

        assertThat(received.get()).contains("queued-payload==");

        sessionA.close();
        sessionB.close();
    }
}
```

- [ ] **Step 2: 运行集成测试**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=RelayIntegrationTest 2>&1 | tail -20
```
Expected: `Tests run: 3, Failures: 0, Errors: 0`

如有失败，检查错误信息修复后再继续。常见问题：
- WebSocket 握手被 Spring Security 拦截 → 检查 SecurityConfig 中 `/ws/relay` 是否已 permitAll
- deviceId 未传 → 检查 URI 中 `?deviceId=xxx` 参数

- [ ] **Step 3: 运行全量测试套件**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test 2>&1 | grep -E "Tests run:|BUILD"
```
Expected: 全部测试通过，`BUILD SUCCESS`。预计总测试数 ≥ 35。

- [ ] **Step 4: 最终 Commit**

```bash
git add backend/src/test/java/app/clipflow/relay/RelayIntegrationTest.java
git commit -m "test(relay): add websocket integration tests and verify full suite"
```

---

## Plan 2 完成检查

- [ ] WebSocket 端点 `ws://<host>/ws/relay?deviceId=xxx` 可连接，JWT 无效时拒绝
- [ ] 在线设备间帧直接路由（不落库）
- [ ] 离线设备帧进 `relay_messages` 队列，重连时自动投递
- [ ] 免费账号 `file_notify` 被拒绝（服务端强制执行）
- [ ] 免费账号 payload > 5 MB 被拒绝
- [ ] `PUT /api/v1/devices/{id}/push-token` 保存 FCM/APNs token
- [ ] `ExpiredMessageCleaner` 每小时清理过期数据
- [ ] 全部测试绿色

---

## 后续计划

Plan 3 将实现 Flutter 客户端骨架（CfThemeData 设计系统 + 首页自适应布局）。Plan 6 将在 Flutter 云端轨道对接时补充 file chunk 上传/下载 REST 端点。
