package com.vikstudios.artura.onboarding

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Email
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.vikstudios.artura.app.LocalUser
import com.vikstudios.artura.core.AType
import com.vikstudios.artura.core.Haptics
import com.vikstudios.artura.core.L
import com.vikstudios.artura.core.Palette
import com.vikstudios.artura.core.PillButton
import com.vikstudios.artura.core.figtree
import com.vikstudios.artura.core.pressable
import com.vikstudios.artura.services.SupabaseAuth
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Sign in, or create an account, with an e-mail and a password (Supabase Auth, no confirmation e-mail). Same as iOS. */
enum class EmailAuthMode { SignIn, Create }

private const val MINIMUM_PASSWORD = 6

/**
 * Opens the e-mail sheet: a small link under Google when creating an account, a full button when the
 * visitor comes to sign in ("I already have an account").
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun EmailAuthLink(large: Boolean, mode: EmailAuthMode, onDone: () -> Unit) {
    var show by remember { mutableStateOf(false) }
    if (large) {
        Row(
            Modifier.fillMaxWidth().height(56.dp).pressable { show = true }
                .clip(CircleShape).background(Palette.bg).border(1.5.dp, Palette.lip, CircleShape),
            horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(Icons.Rounded.Email, null, tint = Palette.ink, modifier = Modifier.size(20.dp))
            Text(L("Sign in with email"), style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.Medium), color = Palette.ink)
        }
    } else {
        Box(Modifier.fillMaxWidth().height(36.dp).pressable { show = true }, contentAlignment = Alignment.Center) {
            Text(L("or continue with email"), style = figtree(14, FontWeight.Medium).copy(textDecoration = TextDecoration.Underline),
                color = Palette.muted)
        }
    }
    if (show) {
        ModalBottomSheet({ show = false }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = Palette.bg) {
            EmailAuthSheet(mode) {
                show = false
                onDone()
            }
        }
    }
}

@Composable
fun EmailAuthSheet(initialMode: EmailAuthMode, onDone: () -> Unit) {
    val user = LocalUser.current
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    var mode by remember { mutableStateOf(initialMode) }
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<String?>(null) }

    val trimmed = email.trim().lowercase()
    val emailValid = Regex("^[^\\s@]+@[^\\s@]+\\.[^\\s@]{2,}$").matches(trimmed)
    val canSubmit = emailValid && password.length >= MINIMUM_PASSWORD && !busy
    val create = mode == EmailAuthMode.Create

    fun explain(error: Throwable): String = when (SupabaseAuth.emailProblem(error)) {
        SupabaseAuth.EmailProblem.WrongPassword -> L("Wrong email or password.")
        SupabaseAuth.EmailProblem.AlreadyRegistered -> L("This email already has an account. Sign in instead.")
        SupabaseAuth.EmailProblem.WeakPassword -> L("Choose a stronger password (at least 6 characters).")
        SupabaseAuth.EmailProblem.InvalidEmail -> L("Enter a valid email address.")
        SupabaseAuth.EmailProblem.TooManyAttempts -> L("Too many attempts. Please wait a minute and try again.")
        SupabaseAuth.EmailProblem.Confirm -> L("Your account is created. Confirm your email with the link we sent you, then sign in.")
        SupabaseAuth.EmailProblem.Network -> L("No connection. Check your internet and try again.")
        SupabaseAuth.EmailProblem.Other -> if (create) L("Couldn't create the account. Please try again.") else L("Couldn't sign in. Please try again.")
    }

    fun submit() {
        if (!canSubmit) {
            if (!emailValid) message = L("Enter a valid email address.")
            else if (password.length < MINIMUM_PASSWORD) message = L("The password needs at least 6 characters.")
            Haptics.warning()
            return
        }
        message = null
        notice = null
        busy = true
        focus.clearFocus()
        val creating = create
        scope.launch {
            try {
                user.connectEmail(trimmed, password, creating)
                busy = false
                Haptics.success()
                delay(150)
                onDone()
            } catch (e: Exception) {
                busy = false
                Haptics.warning()
                message = explain(e)
            }
        }
    }

    fun forgot() {
        message = null
        notice = null
        if (!emailValid) {
            message = L("Enter your email address above, then tap Forgot password.")
            Haptics.warning()
            return
        }
        busy = true
        scope.launch {
            try {
                SupabaseAuth.sendPasswordReset(trimmed)
                notice = L("Check your inbox: we've sent you a link to choose a new password.")
                Haptics.success()
            } catch (e: Exception) {
                message = explain(e)
                Haptics.warning()
            }
            busy = false
        }
    }

    Column(
        Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp)
            .padding(top = 8.dp, bottom = 24.dp).navigationBarsPadding().imePadding(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier.padding(bottom = 4.dp)) {
            Text(if (create) L("Create your account") else L("Sign in with email"),
                style = figtree(24, FontWeight.SemiBold), color = Palette.ink, textAlign = TextAlign.Center)
            Text(if (create) L("Your streak, lessons and collection stay safe, on any phone.")
                else L("Use the email and password of your Artura account."),
                style = AType.body, color = Palette.muted, textAlign = TextAlign.Center)
        }

        Field(email, { email = it }, L("Email"),
            KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false,
                keyboardType = KeyboardType.Email, imeAction = ImeAction.Next))
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Field(password, { password = it }, L("Password"),
                KeyboardOptions(autoCorrectEnabled = false, keyboardType = KeyboardType.Password, imeAction = ImeAction.Go),
                KeyboardActions(onGo = { submit() }), PasswordVisualTransformation())
            if (create) Text(L("At least 6 characters"), style = AType.caption, color = Palette.muted,
                modifier = Modifier.padding(horizontal = 6.dp))
        }

        message?.let { Text(it, style = AType.caption, color = Palette.red, textAlign = TextAlign.Center) }
        notice?.let { Text(it, style = AType.caption, color = Palette.green, textAlign = TextAlign.Center) }

        PillButton(modifier = Modifier.padding(top = 4.dp).alpha(if (canSubmit || busy) 1f else 0.5f), onClick = { submit() }) {
            if (busy) CircularProgressIndicator(color = Palette.bg, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
            else Text(if (create) L("Create my account") else L("Sign in"), style = AType.bodyStrong,
                color = androidx.compose.ui.graphics.Color.White, textAlign = TextAlign.Center)
        }

        if (!create) {
            Box(Modifier.height(40.dp).pressable(enabled = !busy) { forgot() }, contentAlignment = Alignment.Center) {
                Text(L("Forgot password?"), style = figtree(15, FontWeight.SemiBold), color = Palette.blueText)
            }
        }
        Box(Modifier.fillMaxWidth().height(44.dp).pressable(enabled = !busy) {
            mode = if (create) EmailAuthMode.SignIn else EmailAuthMode.Create
            message = null
            notice = null
        }, contentAlignment = Alignment.Center) {
            Text(if (create) L("I already have an account") else L("New to Artura? Create an account"),
                style = figtree(15, FontWeight.SemiBold), color = Palette.blueText, textAlign = TextAlign.Center)
        }
    }
}

@Composable
private fun Field(
    value: String,
    onChange: (String) -> Unit,
    placeholder: String,
    keyboard: KeyboardOptions,
    actions: KeyboardActions = KeyboardActions.Default,
    transformation: VisualTransformation = VisualTransformation.None,
) {
    val shape = RoundedCornerShape(16.dp)
    BasicTextField(
        value = value,
        onValueChange = onChange,
        singleLine = true,
        textStyle = figtree(17, FontWeight.Medium).copy(color = Palette.ink),
        cursorBrush = SolidColor(Palette.blue),
        keyboardOptions = keyboard,
        keyboardActions = actions,
        visualTransformation = transformation,
        modifier = Modifier.fillMaxWidth().height(56.dp).clip(shape).background(Palette.card).border(1.dp, Palette.lip, shape),
        decorationBox = { inner ->
            Box(Modifier.padding(horizontal = 18.dp), contentAlignment = Alignment.CenterStart) {
                if (value.isEmpty()) Text(placeholder, style = figtree(17, FontWeight.Medium), color = Palette.muted)
                inner()
            }
        },
    )
}
