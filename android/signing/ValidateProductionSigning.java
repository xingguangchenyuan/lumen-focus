import java.io.File;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyStore;
import java.security.cert.X509Certificate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Properties;
import javax.naming.ldap.LdapName;
import javax.naming.ldap.Rdn;

/**
 * A source-file Java launcher used before a production build and by Gradle's
 * resolved release-task gate. Reads only explicitly named environment variables
 * and the selected properties file. It never creates a key or prints a secret.
 */
public final class ValidateProductionSigning {
    private static final String PREFIX = "LUMEN_RELEASE_";

    public static void main(String[] args) {
        char[] storePassword = null;
        char[] keyPassword = null;
        int exitCode = 0;
        try {
            if (args.length != 2 || !"--properties".equals(args[0])) {
                fail("Signing validation requires a properties-file path.");
            }
            Path propertiesPath = Path.of(args[1]).toAbsolutePath().normalize();
            Properties properties = new Properties();
            if (Files.isRegularFile(propertiesPath)) {
                try (InputStream input = Files.newInputStream(propertiesPath)) {
                    properties.load(input);
                }
            }
            String environmentStore = environment("STORE_FILE");
            String store = first(environmentStore, properties.getProperty("storeFile"));
            String storeSecret = first(environment("STORE_PASSWORD"), properties.getProperty("storePassword"));
            String alias = first(environment("KEY_ALIAS"), properties.getProperty("keyAlias"));
            String keySecret = first(environment("KEY_PASSWORD"), properties.getProperty("keyPassword"));
            List<String> missing = new ArrayList<>();
            if (empty(store)) missing.add("storeFile");
            if (empty(storeSecret)) missing.add("storePassword");
            if (empty(alias)) missing.add("keyAlias");
            if (empty(keySecret)) missing.add("keyPassword");
            if (!missing.isEmpty()) {
                fail("Production signing configuration is missing: " + String.join(", ", missing)
                    + ". Supply user-owned credentials; use -Mode test only for an explicit test artifact.");
            }
            Path storePath = Path.of(store);
            if (!storePath.isAbsolute()) {
                // The script normalizes env-provided paths against android/ and
                // passes an absolute STORE_FILE. A properties value is relative
                // to that properties file, independent of an ASCII build mirror.
                Path base = !empty(environmentStore)
                    ? Path.of(System.getProperty("user.dir"))
                    : propertiesPath.getParent();
                storePath = base.resolve(storePath);
            }
            storePath = storePath.toAbsolutePath().normalize();
            if (!Files.isRegularFile(storePath) || !Files.isReadable(storePath)) {
                fail("The supplied production signing store is unavailable.");
            }
            if ("debug.keystore".equalsIgnoreCase(storePath.getFileName().toString())
                    || "androiddebugkey".equalsIgnoreCase(alias)) {
                fail("An Android debug identity cannot sign a formal production build.");
            }
            storePassword = storeSecret.toCharArray();
            keyPassword = keySecret.toCharArray();
            KeyStore keyStore = KeyStore.getInstance(storePath.toFile(), storePassword);
            KeyStore.Entry entry = keyStore.getEntry(alias, new KeyStore.PasswordProtection(keyPassword));
            if (!(entry instanceof KeyStore.PrivateKeyEntry)) {
                fail("The supplied production signing alias is not a private-key entry.");
            }
            X509Certificate certificate = (X509Certificate) ((KeyStore.PrivateKeyEntry) entry).getCertificate();
            certificate.checkValidity();
            for (Rdn rdn : new LdapName(certificate.getSubjectX500Principal().getName()).getRdns()) {
                if ("CN".equalsIgnoreCase(rdn.getType())
                        && "Android Debug".equalsIgnoreCase(String.valueOf(rdn.getValue()))) {
                    fail("An Android debug certificate cannot sign a formal production build.");
                }
            }
            // Path only, captured internally by the script; no credentials or
            // certificate details are written to stdout or error diagnostics.
            System.out.println("storeFile=" + storePath);
        } catch (PolicyFailure failure) {
            System.err.println(failure.getMessage());
            exitCode = 2;
        } catch (Exception ignored) {
            System.err.println("Production signing material could not be verified. Check the selected store and credentials.");
            exitCode = 2;
        } finally {
            if (storePassword != null) Arrays.fill(storePassword, '\0');
            if (keyPassword != null) Arrays.fill(keyPassword, '\0');
        }
        if (exitCode != 0) System.exit(exitCode);
    }

    private static boolean empty(String value) { return value == null || value.isEmpty(); }
    private static String environment(String key) { return System.getenv(PREFIX + key); }
    private static String first(String preferred, String fallback) { return preferred == null ? fallback : preferred; }
    private static void fail(String message) {
        throw new PolicyFailure(message);
    }
    private static final class PolicyFailure extends RuntimeException {
        private PolicyFailure(String message) { super(message, null, false, false); }
    }
}
