package com.example.finance_app

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class NetworkSecurityConfigTest {

  private fun resolveAndroidAppFile(relativePath: String): File {
    val candidates = listOf(
      File(relativePath),
      File("app/$relativePath"),
      File("android/app/$relativePath"),
    )
    return candidates.firstOrNull { it.exists() }
      ?: error("Could not locate $relativePath from ${File(".").absolutePath}")
  }

  @Test
  fun debugConfig_allowsOnlyLoopbackAndEmulatorHostWithCleartextDisabledGlobally() {
    val xml = resolveAndroidAppFile("src/debug/res/xml/network_security_config.xml").readText()
    assertTrue(xml.contains("""<base-config cleartextTrafficPermitted="false" />"""))
    assertTrue(xml.contains("""<domain includeSubdomains="false">127.0.0.1</domain>"""))
    assertTrue(xml.contains("""<domain includeSubdomains="false">localhost</domain>"""))
    assertTrue(xml.contains("""<domain includeSubdomains="false">10.0.2.2</domain>"""))
    assertFalse(xml.contains("""includeSubdomains="true""""))
  }

  @Test
  fun releaseConfig_remainsStrictlyHttpsOnlyWithoutCleartextExceptions() {
    val xml = resolveAndroidAppFile("src/main/res/xml/network_security_config.xml").readText()
    assertTrue(xml.contains("""<base-config cleartextTrafficPermitted="false" />"""))
    assertFalse(xml.contains("""cleartextTrafficPermitted="true""""))
    assertFalse(xml.contains("10.0.2.2"))
    assertFalse(xml.contains("127.0.0.1"))
    assertFalse(xml.contains("localhost"))
  }
}
