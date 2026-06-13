package app.clipflow.common.config;

import app.clipflow.device.DeviceRepository;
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
    private final DeviceRepository deviceRepository;

    public JwtHandshakeInterceptor(JwtService jwtService, DeviceRepository deviceRepository) {
        this.jwtService = jwtService;
        this.deviceRepository = deviceRepository;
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

        String deviceIdStr = extractQueryParam(request, "deviceId");
        if (deviceIdStr == null || deviceIdStr.isBlank()) {
            return false;
        }

        UUID deviceId;
        try {
            deviceId = UUID.fromString(deviceIdStr);
        } catch (IllegalArgumentException e) {
            return false;
        }

        // Verify the device belongs to this account — prevents stealing offline messages
        if (!deviceRepository.existsByIdAndAccountId(deviceId, accountId)) {
            return false;
        }

        attributes.put("accountId", accountId.toString());
        attributes.put("isPro", isPro);
        attributes.put("deviceId", deviceIdStr);
        return true;
    }

    @Override
    public void afterHandshake(ServerHttpRequest request, ServerHttpResponse response,
                               WebSocketHandler wsHandler, Exception exception) {}

    private String extractToken(ServerHttpRequest request) {
        String authHeader = request.getHeaders().getFirst("Authorization");
        if (authHeader != null && authHeader.startsWith("Bearer ")) {
            return authHeader.substring(7);
        }
        return extractQueryParam(request, "token");
    }

    private String extractQueryParam(ServerHttpRequest request, String param) {
        if (!(request instanceof ServletServerHttpRequest servletRequest)) return null;
        return servletRequest.getServletRequest().getParameter(param);
    }
}
