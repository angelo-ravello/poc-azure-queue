package pe.aravello.infrastructure.rest.auth;

import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.FormParam;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.MediaType;
import org.eclipse.microprofile.rest.client.inject.RegisterRestClient;

/**
 * Token endpoint of the auth server (OAuth 2.0 client credentials, RFC 6749 section 4.4). Every
 * value goes in an {@code application/x-www-form-urlencoded} body, so the client secret stays out
 * of the URL and of access logs. Never enable REST client request logging for {@code auth-server}:
 * it would write the body, secret included, to the logs.
 */
@RegisterRestClient(configKey = "auth-server")
@Path("/oauth2/token")
public interface AuthServerRestClient {

    String CLIENT_CREDENTIALS = "client_credentials";

    @POST
    @Consumes(MediaType.APPLICATION_FORM_URLENCODED)
    @Produces(MediaType.APPLICATION_JSON)
    TokenResponse requestToken(@FormParam("grant_type") String grantType,
                               @FormParam("client_id") String clientId,
                               @FormParam("client_secret") String clientSecret,
                               @FormParam("scope") String scope);
}
