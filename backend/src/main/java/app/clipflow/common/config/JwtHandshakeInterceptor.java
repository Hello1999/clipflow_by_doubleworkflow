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
