package com.minimal.buttonassistant.button_assistant

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

/**
 * Fullscreen focus shield displayed when a user tries to open an app during its
 * scheduled block period or tries to scroll YouTube Shorts past the daily limit.
 */
class BlockedAppActivity : Activity() {

    companion object {
        const val EXTRA_TITLE = "extra_title"
        const val EXTRA_SUBTITLE = "extra_subtitle"
        const val EXTRA_BADGE = "extra_badge"
        const val EXTRA_IS_SHORTS = "extra_is_shorts"
        const val EXTRA_BROWSER_PACKAGE = "extra_browser_package"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val badge = intent.getStringExtra(EXTRA_BADGE) ?: "FOCUS SHIELD"
        val title = intent.getStringExtra(EXTRA_TITLE) ?: "App Restricted"
        val subtitle = intent.getStringExtra(EXTRA_SUBTITLE)
            ?: "This app is currently blocked during your scheduled focus period."
        val isShorts = intent.getBooleanExtra(EXTRA_IS_SHORTS, false)
        val browserPkg = intent.getStringExtra(EXTRA_BROWSER_PACKAGE)
        val isStrictLocked = AppShieldConfig.isStrictLockActive(this)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#090D16"))
            setPadding(dp(28), dp(48), dp(28), dp(48))
        }

        val badgeView = TextView(this).apply {
            text = badge
            textSize = 11f
            typeface = Typeface.DEFAULT_BOLD
            letterSpacing = 0.12f
            setTextColor(if (isShorts) Color.parseColor("#F43F5E") else Color.parseColor("#38BDF8"))
            setPadding(dp(14), dp(6), dp(14), dp(6))
            background = GradientDrawable().apply {
                cornerRadius = dp(20).toFloat()
                setColor(if (isShorts) Color.parseColor("#24F43F5E") else Color.parseColor("#2438BDF8"))
                setStroke(dp(1), if (isShorts) Color.parseColor("#66F43F5E") else Color.parseColor("#6638BDF8"))
            }
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(24), dp(28), dp(24), dp(24))
            background = GradientDrawable().apply {
                cornerRadius = dp(24).toFloat()
                setColor(Color.parseColor("#111827"))
                setStroke(dp(1), Color.parseColor("#263248"))
            }
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                topMargin = dp(20)
            }
        }

        val titleView = TextView(this).apply {
            text = title
            textSize = 22f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#F8FAFC"))
        }

        val subtitleView = TextView(this).apply {
            text = subtitle
            textSize = 14f
            gravity = Gravity.CENTER
            setLineSpacing(dp(4).toFloat(), 1.0f)
            setTextColor(Color.parseColor("#94A3B8"))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                topMargin = dp(12)
            }
        }

        val primaryBtn = Button(this).apply {
            text = when {
                !browserPkg.isNullOrBlank() -> "Continue Browsing Other Sites"
                isShorts -> "Back to Home Screen"
                else -> "Stay Focused • Go Home"
            }
            isAllCaps = false
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#080D1B"))
            background = GradientDrawable().apply {
                cornerRadius = dp(14).toFloat()
                setColor(Color.parseColor("#45E6B0"))
            }
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(50)
            ).apply {
                topMargin = dp(24)
            }
            setOnClickListener {
                if (!browserPkg.isNullOrBlank()) {
                    openSafeBrowserPage(browserPkg)
                } else {
                    goHome()
                }
            }
        }

        val secondaryHomeBtn = if (!browserPkg.isNullOrBlank()) {
            Button(this).apply {
                text = "Go to Home Screen"
                isAllCaps = false
                textSize = 13f
                setTextColor(Color.parseColor("#A6B3C8"))
                background = GradientDrawable().apply {
                    cornerRadius = dp(14).toFloat()
                    setColor(Color.parseColor("#192941"))
                    setStroke(dp(1), Color.parseColor("#233552"))
                }
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    dp(46)
                ).apply {
                    topMargin = dp(10)
                }
                setOnClickListener {
                    goHome()
                }
            }
        } else {
            null
        }

        val openAssistantBtn = if (!isStrictLocked) {
            Button(this).apply {
                text = "Manage Rules in Azovyn"
                isAllCaps = false
                textSize = 13f
                setTextColor(Color.parseColor("#A6B3C8"))
                background = GradientDrawable().apply {
                    cornerRadius = dp(14).toFloat()
                    setColor(Color.parseColor("#121F34"))
                    setStroke(dp(1), Color.parseColor("#233552"))
                }
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    dp(46)
                ).apply {
                    topMargin = dp(10)
                }
                setOnClickListener {
                    val intent = Intent(this@BlockedAppActivity, MainActivity::class.java).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                    }
                    startActivity(intent)
                    finish()
                }
            }
        } else {
            null
        }

        card.addView(titleView)
        card.addView(subtitleView)
        card.addView(primaryBtn)
        secondaryHomeBtn?.let { card.addView(it) }
        openAssistantBtn?.let { card.addView(it) }

        root.addView(badgeView)
        root.addView(card)
        setContentView(root)
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        goHome()
    }

    private fun openSafeBrowserPage(browserPkg: String) {
        try {
            val safeIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com")).apply {
                setPackage(browserPkg)
                putExtra("com.android.browser.application_id", browserPkg)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            startActivity(safeIntent)
            finish()
        } catch (_: Exception) {
            goHome()
        }
    }

    private fun goHome() {
        val homeIntent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_HOME)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK
        }
        startActivity(homeIntent)
        finish()
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()
    }
}
