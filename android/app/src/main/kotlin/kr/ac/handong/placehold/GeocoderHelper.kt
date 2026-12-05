package kr.ac.handong.placehold

import android.content.Context
import android.location.Address
import android.location.Geocoder
import java.util.Locale
import java.util.concurrent.Executors

/**
 * 주소 검색(장소명 → 좌표)과 역지오코딩(좌표 → 주소).
 * 별도 API 키 없이 기기의 Geocoder(Google 서비스가 있는 기기에서 동작)를 쓴다.
 *
 * 버전 분기:
 *  API 33+ : 결과를 리스너로 비동기로 받는 새 API
 *  API 32- : 블로킹 API(deprecated) → 메인 스레드를 막지 않도록 백그라운드 스레드에서 호출
 */
object GeocoderHelper {
    private val io = Executors.newSingleThreadExecutor()

    fun search(c: Context, query: String, done: (List<Map<String, Any>>) -> Unit) {
        if (!Geocoder.isPresent()) { done(emptyList()); return }
        val g = Geocoder(c, Locale.KOREA)
        val onResult = { list: List<Address> -> done(list.map { it.toMap() }) }
        if (VersionPolicy.hasAsyncGeocoder) {
            g.getFromLocationName(query, 5, object : Geocoder.GeocodeListener {
                override fun onGeocode(addresses: MutableList<Address>) = onResult(addresses)
                override fun onError(errorMessage: String?) = onResult(emptyList())
            })
        } else {
            io.execute {
                val r = try {
                    @Suppress("DEPRECATION")
                    g.getFromLocationName(query, 5) ?: emptyList()
                } catch (_: Exception) { emptyList() }
                onResult(r)
            }
        }
    }

    fun reverse(c: Context, lat: Double, lng: Double, done: (String?) -> Unit) {
        if (!Geocoder.isPresent()) { done(null); return }
        val g = Geocoder(c, Locale.KOREA)
        if (VersionPolicy.hasAsyncGeocoder) {
            g.getFromLocation(lat, lng, 1, object : Geocoder.GeocodeListener {
                override fun onGeocode(addresses: MutableList<Address>) = done(addresses.firstOrNull()?.short())
                override fun onError(errorMessage: String?) = done(null)
            })
        } else {
            io.execute {
                val r = try {
                    @Suppress("DEPRECATION")
                    g.getFromLocation(lat, lng, 1)?.firstOrNull()?.short()
                } catch (_: Exception) { null }
                done(r)
            }
        }
    }

    private fun Address.short(): String {
        val full = getAddressLine(0) ?: return listOfNotNull(adminArea, locality, thoroughfare).joinToString(" ")
        return full.removePrefix("대한민국 ").trim()
    }

    private fun Address.toMap(): Map<String, Any> = mapOf(
        "lat" to latitude,
        "lng" to longitude,
        "address" to short(),
        "name" to (featureName ?: short()),
    )
}
