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
