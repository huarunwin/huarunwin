package win.huarun.huarunwin.proxy

import android.content.ContextWrapper
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.follow.clash.core.engineRunning
import com.google.gson.JsonParser
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** Runs against the APK's actual JNI ABI. No account, external service, or VPN permission needed. */
@RunWith(AndroidJUnit4::class)
class ProxyCoreTest {
    // Return an A record for the test name only. No packet leaves the device.
    private fun answerDns(socket: DatagramSocket): String {
        val packet = DatagramPacket(ByteArray(2048), 2048)
        socket.receive(packet)
        val data = packet.data
        var end = 12
        val labels = mutableListOf<String>()
        while (data[end] != 0.toByte()) {
            val length = data[end++].toInt()
            labels.add(String(data, end, length, Charsets.US_ASCII))
            end += length
        }
        val name = labels.joinToString(".")
        check(name == "dashboard.test")
        val answer = data.copyOf(end + 5)
        answer[2] = 0x81.toByte()
        answer[3] = 0x80.toByte()
        answer[7] = 1
        answer[11] = 0
        val body = answer + byteArrayOf(
            0xc0.toByte(), 12, 0, 1, 0, 1, 0, 0, 0, 10, 0, 4, 127, 0, 0, 1,
        )
        socket.send(DatagramPacket(body, body.size, packet.socketAddress))
        return name
    }

    private fun document(mode: String, selection: String, vpn: Boolean = false) = """
        {"itemsVersion":1,"selected":"demo","mode":"$mode","vpn":$vpn,"profiles":[
          {"id":"demo","name":"Test","updated":0,"picks":{"Example":"$selection"},
           "body":{"proxies":[{"name":"Local","type":"socks5","server":"127.0.0.1","port":1080}],
                   "proxy-groups":[{"name":"Example","type":"select","proxies":["DIRECT","REJECT","Local"]}],
                   "rules":["MATCH,Example"],"ipv6":false,"geo-auto-update":false,
                   "dns":{"enable":true,"ipv6":false,"enhanced-mode":"fake-ip",
                          "nameserver":["system"],"proxy-server-nameserver":["system"]}}}
        ]}
    """.trimIndent()

    @Test
    fun applySelectAndForwardLoopback() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val directory = File(context.cacheDir, "concord-test-" + System.nanoTime()).apply { mkdirs() }
        val isolated = object : ContextWrapper(context) {
            override fun getNoBackupFilesDir() = directory
        }
        val executor = Executors.newSingleThreadExecutor()
        try {
            ProxyCore.worker.submit {
                ProxyCore.init(isolated, observeNetwork = false)
                val initial = document("rule", "DIRECT")
                assertTrue(runCatching { ProxyCore.change(initial, "apply", null) }.isFailure)
                val decoded = JsonParser.parseString(ProxyCore.convert("socks5://127.0.0.1:1080#Local\n"))
                    .asJsonObject.getAsJsonArray("proxies").single().asJsonObject
                assertEquals("Local", decoded["name"].asString)
                assertEquals("socks5", decoded["type"].asString)
                assertFalse(File(directory, "proxy/core/subscription.txt").exists())
                assertEquals("127.0.0.1:53", dnsEndpoint(InetAddress.getByName("127.0.0.1")))
                assertTrue(dnsEndpoint(InetAddress.getByName("::1")).endsWith("]:53"))
                assertNull(ProxyCore.restore()["document"])
                val store = File(directory, "proxy/profiles.json")
                store.writeText(initial.replace("\"Example\":\"DIRECT\"", "\"Example\":false"))
                assertEquals(true, ProxyCore.restore()["damaged"])
                store.writeText("{")
                assertEquals(true, ProxyCore.restore()["damaged"])
                assertEquals("{", store.readText())
                assertTrue(runCatching { ProxyCore.change(initial, "apply", null) }.isFailure)
                store.writeText("changed")
                assertTrue(runCatching { ProxyCore.discardDamaged() }.isFailure)
                assertEquals(true, ProxyCore.restore()["damaged"])
                ProxyCore.discardDamaged()
                assertTrue(store.readText().contains("\"profiles\":[]"))
                store.writeText(initial.replace("\"itemsVersion\":1", "\"itemsVersion\":2"))
                assertEquals(true, ProxyCore.restore()["unsupported"])
                assertTrue(runCatching { ProxyCore.discardDamaged() }.isFailure)
                assertTrue(runCatching { ProxyCore.change(initial, "apply", null) }.isFailure)
                assertTrue(store.readText().contains("\"itemsVersion\":2"))
                store.writeText(initial.replace("MATCH,Example", "NOT-A-RULE"))
                assertTrue(store.renameTo(File(store.path + ".bak")))
                assertEquals(true, ProxyCore.restore()["inactive"])
                assertTrue(store.exists())
                assertFalse(ProxyCore.configured)
                assertTrue(runCatching { ProxyCore.start() }.isFailure)
                val groups = ProxyCore.change(initial, "apply", null)
                assertTrue(groups!!.contains("Example"))
                assertFalse(ProxyCore.client.engineRunning())
                val picked = document("rule", "REJECT")
                val updated = ProxyCore.change(picked, "pick", "Example")
                val group = JsonParser.parseString(updated).asJsonObject.getAsJsonArray("groups")
                    .first { it.asJsonObject["name"].asString == "Example" }.asJsonObject
                assertEquals("REJECT", group["now"].asString)
                val direct = document("direct", "REJECT")
                ProxyCore.change(direct, "mode", null)
                assertEquals("direct", ProxyCore.client.call("config.general")!!.asJsonObject["mode"].asString)
                val broken = direct.replace("MATCH,Example", "NOT-A-RULE")
                assertTrue(runCatching { ProxyCore.change(broken, "apply", null) }.isFailure)
                val extra = JsonParser.parseString(direct).asJsonObject
                val invalid = JsonParser.parseString(broken).asJsonObject.getAsJsonArray("profiles")[0].asJsonObject
                invalid.addProperty("id", "other")
                extra.getAsJsonArray("profiles").add(invalid)
                assertTrue(runCatching { ProxyCore.change(extra.toString(), "save", null) }.isFailure)
                assertEquals(direct, File(directory, "proxy/profiles.json").readText())
                ProxyCore.start()
                assertTrue(ProxyCore.client.engineRunning())
            }.get(180, TimeUnit.SECONDS)

            DatagramSocket(0, InetAddress.getByName("127.0.0.1")).use { socket ->
                socket.soTimeout = 10000
                val query = executor.submit<String> { answerDns(socket) }
                ProxyCore.client.call("network.update", mapOf(
                    "dnsServers" to listOf("127.0.0.1:${socket.localPort}"), "interfaceChanged" to true,
                ))
                val result = ProxyCore.client.call("dns.query", mapOf("name" to "dashboard.test", "qtype" to "A"))
                assertEquals("dashboard.test", query.get(12, TimeUnit.SECONDS))
                assertTrue(result.toString().contains("127.0.0.1"))
            }

            ServerSocket(0, 1, InetAddress.getByName("127.0.0.1")).use { server ->
                server.soTimeout = 8000
                val response = executor.submit<String> {
                    server.accept().use { peer ->
                        peer.soTimeout = 5000
                        val line = peer.getInputStream().bufferedReader().readLine()
                        peer.getOutputStream().write(
                            "HTTP/1.1 200 OK\r\nContent-Length: 9\r\nConnection: close\r\n\r\nproxy-ok\n".toByteArray())
                        line
                    }
                }
                Socket("127.0.0.1", ProxyCore.LOCAL_PORT).use { socket ->
                    socket.soTimeout = 8000
                    val host = "127.0.0.1:${server.localPort}"
                    socket.getOutputStream().write(
                        "GET http://$host/test HTTP/1.1\r\nHost: $host\r\nConnection: close\r\n\r\n".toByteArray())
                    assertTrue(socket.getInputStream().bufferedReader().readText().contains("proxy-ok"))
                }
                assertEquals("GET /test HTTP/1.1", response.get(10, TimeUnit.SECONDS))
            }
            ProxyCore.worker.submit {
                val basic = JsonParser.parseString(ProxyCore.metrics()).asJsonObject
                assertTrue(basic.has("rss"))
                assertFalse(basic.has("connections"))
                val detail = JsonParser.parseString(ProxyCore.metrics(includeConnections = true)).asJsonObject
                assertTrue(detail.getAsJsonObject("connections")["open"].asInt >= 0)
                ProxyCore.client.call("engine.stop")
                assertFalse(ProxyCore.client.engineRunning())
                ProxyCore.change(document("rule", "DIRECT", vpn = true), "apply", null)
                assertEquals(0, ProxyCore.client.call("config.general")!!.asJsonObject["mixedPort"].asInt)
                assertFalse(File(directory, "proxy/core/selected.yaml").exists())
                val cleared = """{"itemsVersion":1,"profiles":[],"selected":null,"mode":"rule","vpn":true}"""
                assertNull(ProxyCore.change(cleared, "apply", null))
                assertFalse(ProxyCore.configured)
                assertEquals(cleared, File(directory, "proxy/profiles.json").readText())
            }.get(120, TimeUnit.SECONDS)
        } finally {
            executor.shutdownNow()
            runCatching { ProxyCore.client.callIfRunning("engine.stop") }
            directory.deleteRecursively()
        }
    }
}
