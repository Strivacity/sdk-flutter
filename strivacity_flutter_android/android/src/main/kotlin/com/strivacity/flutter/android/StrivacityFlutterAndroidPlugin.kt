package com.strivacity.flutter.android

import android.app.Activity
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.CreatePublicKeyCredentialRequest
import androidx.credentials.CreatePublicKeyCredentialResponse
import androidx.credentials.GetCredentialResponse
import androidx.credentials.PublicKeyCredential
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.GetCredentialException
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.longOrNull

/** StrivacityFlutterAndroidPlugin */
class StrivacityFlutterAndroidPlugin :
    FlutterPlugin,
    MethodCallHandler,
    ActivityAware {

    private lateinit var channel: MethodChannel
    private var activity: Activity? = null
    private lateinit var credentialManager: CredentialManager
    private val coroutineScope = CoroutineScope(Dispatchers.IO)

    /**
     * Dedicated JSON serializer for WebAuthn/passkey request payloads.
     *
     * `explicitNulls = false` is required here so nullable properties are omitted from the
     * serialized JSON instead of being emitted as `"field": null`. The WebAuthn request JSON
     * consumed by Android credential APIs expects absent optional fields to stay absent, and
     * changing this back to the default serializer configuration can produce non-compliant payloads.
     */
    private val jsonConverter: Json by lazy {
        Json {
            ignoreUnknownKeys = true
            explicitNulls = false
        }
    }

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "strivacity_flutter/passkey")
        channel.setMethodCallHandler(this)
        credentialManager = CredentialManager.create(flutterPluginBinding.applicationContext)
    }

    override fun onMethodCall(
        call: MethodCall,
        result: Result
    ) {
        when (call.method) {
            "authenticate" -> {
                val assertionOptions = call.arguments as? Map<String, Any>
                if (assertionOptions == null) {
                    result.error("INVALID_ARGS", "Assertion options are required", null)
                    return
                }
                handleAuthenticate(assertionOptions, result)
            }
            "enroll" -> {
                val enrollOptions = call.arguments as? Map<String, Any>
                if (enrollOptions == null) {
                    result.error("INVALID_ARGS", "Enroll options are required", null)
                    return
                }
                handleEnroll(enrollOptions, result)
            }
            "isAvailable" -> {
                result.success(true)
            }
            else -> {
                result.notImplemented()
            }
        }
    }

    private fun handleAuthenticate(assertionOptions: Map<String, Any>, result: Result) {
        val currentActivity = activity
        if (currentActivity == null) {
            result.error("NO_ACTIVITY", "Activity not available", null)
            return
        }

        coroutineScope.launch {
            try {
                val requestJson = assertionOptions.toJsonObject().toString()
                val getPublicKeyCredentialOption = GetPublicKeyCredentialOption(requestJson = requestJson)
                val getCredentialRequest = GetCredentialRequest(listOf(getPublicKeyCredentialOption))
                val credentialResponse = credentialManager.getCredential(
                    request = getCredentialRequest,
                    context = currentActivity
                )

                handleGetCredentialResponse(credentialResponse, result)
            } catch (e: GetCredentialException) {
                result.error("AUTHENTICATION_FAILED", e.message ?: "Unknown error", mapOf(
                    "type" to e.type,
                    "errorMessage" to (e.errorMessage ?: ""),
                    "stackTrace" to e.stackTraceToString()
                ))
            } catch (e: Exception) {
                result.error("ERROR", e.message ?: "Unknown error", e.stackTraceToString())
            }
        }
    }

    private fun handleEnroll(enrollOptions: Map<String, Any>, result: Result) {
        val currentActivity = activity
        if (currentActivity == null) {
            result.error("NO_ACTIVITY", "Activity not available", null)
            return
        }

        coroutineScope.launch {
            try {
                val requestJson = enrollOptions.toJsonObject().toString()

                val createPublicKeyCredentialRequest = CreatePublicKeyCredentialRequest(
                    requestJson = requestJson,
                    preferImmediatelyAvailableCredentials = false
                )

                val credentialResponse = credentialManager.createCredential(
                    request = createPublicKeyCredentialRequest,
                    context = currentActivity
                )

                handleCreateCredentialResponse(credentialResponse, result)
            } catch (e: CreateCredentialException) {
                result.error("ENROLLMENT_FAILED", e.message ?: "Unknown error", mapOf(
                    "type" to e.type,
                    "errorMessage" to (e.errorMessage ?: ""),
                    "stackTrace" to e.stackTraceToString()
                ))
            } catch (e: Exception) {
                result.error("ERROR", e.message ?: "Unknown error", e.stackTraceToString())
            }
        }
    }

    private fun handleGetCredentialResponse(response: GetCredentialResponse, result: Result) {
        when (val credential = response.credential) {
            is PublicKeyCredential -> {
                val responseJson = credential.authenticationResponseJson
                val resultMap = jsonConverter.parseToJsonElement(responseJson).jsonObject.toMap()
                result.success(resultMap)
            }
            else -> {
                result.error("UNKNOWN_CREDENTIAL", "Unexpected credential type", null)
            }
        }
    }

    private fun handleCreateCredentialResponse(response: androidx.credentials.CreateCredentialResponse, result: Result) {
        when (response) {
            is CreatePublicKeyCredentialResponse -> {
                val responseJson = response.registrationResponseJson
                val resultMap = jsonConverter.parseToJsonElement(responseJson).jsonObject.toMap()
                result.success(resultMap)
            }
            else -> {
                result.error("UNKNOWN_RESPONSE", "Unexpected response type", null)
            }
        }
    }

    private fun JsonObject.toMap(): Map<String, Any?> =
        entries.associate { (key, value) -> key to value.toAny() }

    private fun JsonElement.toAny(): Any? = when (this) {
        is JsonNull -> null
        is JsonPrimitive -> booleanOrNull ?: longOrNull ?: doubleOrNull ?: content
        is JsonObject -> toMap()
        is JsonArray -> map { it.toAny() }
    }

    private fun Map<String, Any?>.toJsonObject(): JsonObject = buildJsonObject {
        forEach { (key, value) -> put(key, value.toJsonElement()) }
    }

    private fun Any?.toJsonElement(): JsonElement = when (this) {
        null -> JsonNull
        is Boolean -> JsonPrimitive(this)
        is Number -> JsonPrimitive(this)
        is String -> JsonPrimitive(this)
        is Map<*, *> -> @Suppress("UNCHECKED_CAST") (this as Map<String, Any?>).toJsonObject()
        is List<*> -> JsonArray(this.map { it.toJsonElement() })
        else -> JsonPrimitive(toString())
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivity() {
        activity = null
    }
}
