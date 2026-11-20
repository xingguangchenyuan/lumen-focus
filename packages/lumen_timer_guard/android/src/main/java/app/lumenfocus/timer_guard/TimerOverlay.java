package app.lumenfocus.timer_guard;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.Point;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.hardware.display.DisplayManager;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;
import android.util.Log;
import android.util.TypedValue;
import android.view.Display;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.util.function.BiConsumer;

/** One small, non-focusable, independently ticking window. Main looper only. */
final class TimerOverlay {
    private static final String TAG = "LumenTimerOverlay";
    private static final int INK = 0xff171a20;
    private static final int RULE = 0xff3a424d;
    private static final int PAPER = 0xfff4f3ef;
    private static final int FOCUS = 0xffb8bef7;
    private static final int REST = 0xffa6decd;
    private static final int PAUSED = 0xfff1cb9a;

    private final Context app;
    private final Runnable onOpen;
    private final BiConsumer<TimerDisplaySnapshot, String> onControl;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable tick = this::drawTime;

    private Context context;
    private WindowManager wm;
    private LinearLayout frame;
    private LinearLayout readout;
    private TextView time;
    private TextView phase;
    private ImageButton control;
    private Dial dial;
    private WindowManager.LayoutParams params;
    private TimerDisplaySnapshot snapshot;
    private boolean capsule;
    private boolean attached;
    private Rect safe;
    private float anchoredX = 1f;
    private float anchoredY = .43f;

    TimerOverlay(Context context, Runnable onOpen, BiConsumer<TimerDisplaySnapshot, String> onControl) {
        app = context;
        this.onOpen = onOpen;
        this.onControl = onControl;
    }

    void show(TimerDisplaySnapshot next) {
        try {
            if (frame == null || capsule != next.capsule) {
                hide();
                capsule = next.capsule;
                build();
            }
            snapshot = next;
            phase.setText(next.statusLabel());
            String action = next.control();
            control.setVisibility(action == null ? View.GONE : View.VISIBLE);
            if (action != null) {
                boolean resume = "resume".equals(action);
                control.setImageResource(resume ? android.R.drawable.ic_media_play : android.R.drawable.ic_media_pause);
                String label = resume ? (next.chinese ? "\u7ee7\u7eed" : "Resume") : (next.chinese ? "\u6682\u505c" : "Pause");
                control.setContentDescription(label);
                if (Build.VERSION.SDK_INT >= 26) control.setTooltipText(label);
            }
            if (!drawTime()) return;
            position();
            if (!attached) {
                wm.addView(frame, params);
                attached = true;
            } else {
                wm.updateViewLayout(frame, params);
            }
        } catch (RuntimeException error) {
            // Permission and display can disappear between a check and add/update.
            hide();
            Log.w(TAG, "Could not show timer overlay", error);
        }
    }

    void hide() {
        handler.removeCallbacks(tick);
        if (attached && frame != null) {
            try {
                wm.removeViewImmediate(frame);
            } catch (IllegalArgumentException ignored) {
                // WindowManager already removed the view.
            }
        }
        attached = false;
        frame = null;
        readout = null;
        time = null;
        phase = null;
        control = null;
        dial = null;
        params = null;
        safe = null;
        snapshot = null;
        wm = null;
        context = null;
    }

    private void build() {
        final int type = Build.VERSION.SDK_INT >= 26
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        DisplayManager displays = app.getSystemService(DisplayManager.class);
        Display display = displays == null ? null : displays.getDisplay(Display.DEFAULT_DISPLAY);
        context = display == null ? app : app.createDisplayContext(display);
        if (Build.VERSION.SDK_INT >= 30 && display != null) context = context.createWindowContext(type, null);
        wm = context.getSystemService(WindowManager.class);
        params = new WindowManager.LayoutParams(0, 0, type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT);
        params.setTitle("Lumen Focus timer");
        params.gravity = Gravity.TOP | Gravity.LEFT;
        if (Build.VERSION.SDK_INT >= 30) params.setFitInsetsTypes(0);

        frame = new LinearLayout(context);
        frame.setGravity(Gravity.CENTER_VERTICAL);
        frame.setElevation(dp(3));
        GradientDrawable surface = new GradientDrawable();
        surface.setColor(INK);
        surface.setStroke(dp(1), RULE);
        surface.setCornerRadius(dp(capsule ? 40 : 16));
        frame.setBackground(surface);
        frame.setClipToOutline(true);
        frame.setPadding(dp(1), dp(1), dp(1), dp(1));

        readout = new LinearLayout(context);
        readout.setGravity(Gravity.CENTER_VERTICAL);
        readout.setPadding(dp(12), dp(3), dp(8), dp(3));
        readout.setMinimumHeight(dp(48));
        readout.setOnClickListener(view -> onOpen.run());
        readout.setFocusable(true);
        setTouchFeedback(readout);
        if (!capsule) readout.setOnTouchListener(new Drag());
        frame.addView(readout, new LinearLayout.LayoutParams(0, -2, 1));

        dial = new Dial(context);
        dial.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        readout.addView(dial, new LinearLayout.LayoutParams(dp(26), dp(26)));

        time = label(22, PAPER, Typeface.MONOSPACE);
        time.setFontFeatureSettings("'tnum'");
        phase = label(12, FOCUS, Typeface.create("sans-serif-medium", Typeface.NORMAL));
        LinearLayout text = new LinearLayout(context);
        text.setOrientation(capsule ? LinearLayout.HORIZONTAL : LinearLayout.VERTICAL);
        text.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout.LayoutParams textParams = new LinearLayout.LayoutParams(0, -2, 1);
        textParams.leftMargin = dp(9);
        readout.addView(text, textParams);
        text.addView(time, new LinearLayout.LayoutParams(capsule ? -2 : -1, -2));
        LinearLayout.LayoutParams phaseParams = new LinearLayout.LayoutParams(capsule ? 0 : -1, -2, capsule ? 1 : 0);
        if (capsule) phaseParams.leftMargin = dp(9);
        text.addView(phase, phaseParams);

        control = new ImageButton(context);
        setTouchFeedback(control);
        control.setColorFilter(PAPER);
        control.setScaleType(android.widget.ImageView.ScaleType.FIT_CENTER);
        control.setPadding(dp(13), dp(13), dp(13), dp(13));
        control.setOnClickListener(view -> {
            TimerDisplaySnapshot current = snapshot;
            if (current != null) {
                String action = current.control();
                if (action != null) onControl.accept(current, action);
            }
        });
        frame.addView(control, new LinearLayout.LayoutParams(dp(48), dp(48)));
    }

    private TextView label(float size, int color, Typeface typeface) {
        TextView label = new TextView(context);
        label.setTextSize(TypedValue.COMPLEX_UNIT_SP, size);
        label.setTextColor(color);
        label.setTypeface(typeface);
        label.setIncludeFontPadding(false);
        label.setSingleLine(true);
        label.setEllipsize(TextUtils.TruncateAt.END);
        label.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        return label;
    }

    private void setTouchFeedback(View view) {
        TypedValue value = new TypedValue();
        if (context.getTheme().resolveAttribute(android.R.attr.selectableItemBackground, value, true)) {
            view.setBackgroundResource(value.resourceId);
        }
    }

    private boolean drawTime() {
        handler.removeCallbacks(tick);
        TimerDisplaySnapshot current = snapshot;
        if (current == null) return false;
        long remaining = current.remainingAt(System.currentTimeMillis());
        if (remaining == 0) {
            hide();
            return false;
        }
        String clock = TimerDisplaySnapshot.clock(remaining);
        time.setText(clock);
        int color = current.paused ? PAUSED : "focus".equals(current.phase) ? FOCUS : REST;
        phase.setTextColor(color);
        dial.setTime((remaining + 999) / 1000, color);
        String paused = current.paused ? ", " + current.statusLabel() : "";
        readout.setContentDescription(current.phaseLabel() + ", " + clock + paused + ", "
                + (current.chinese ? "\u8fd4\u56de\u8ba1\u65f6" : "Open timer"));
        if (!current.paused) handler.postDelayed(tick, (remaining - 1) % 1000 + 1);
        return true;
    }

    private void position() {
        safe = bounds();
        int preferred = dp(capsule ? 254 : 190);
        // Keep large-font text readable on standard phones, within the safe area.
        int relaxed = Math.round(preferred * Math.min(1.35f, Math.max(1f, context.getResources().getConfiguration().fontScale)));
        params.width = Math.max(1, Math.min(relaxed, safe.width()));
        frame.measure(View.MeasureSpec.makeMeasureSpec(params.width, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(safe.height(), View.MeasureSpec.AT_MOST));
        params.height = Math.max(1, frame.getMeasuredHeight());
        int horizontal = Math.max(0, safe.width() - params.width);
        int vertical = Math.max(0, safe.height() - params.height);
        params.x = safe.left + Math.round(horizontal * (capsule ? .5f : anchoredX));
        params.y = safe.top + (capsule ? 0 : Math.round(vertical * anchoredY));
    }

    @SuppressWarnings("deprecation")
    private Rect bounds() {
        Rect result;
        if (Build.VERSION.SDK_INT >= 30) {
            var metrics = wm.getCurrentWindowMetrics();
            Rect display = metrics.getBounds();
            Insets insets = metrics.getWindowInsets().getInsetsIgnoringVisibility(
                    WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            result = new Rect(insets.left, insets.top, display.width() - insets.right, display.height() - insets.bottom);
        } else {
            Display display = wm.getDefaultDisplay();
            Point full = new Point();
            Point available = new Point();
            display.getRealSize(full);
            display.getSize(available);
            int lateral = Math.max(0, full.x - available.x);
            int bottom = Math.max(0, full.y - available.y);
            int statusId = context.getResources().getIdentifier("status_bar_height", "dimen", "android");
            int top = statusId != 0 ? context.getResources().getDimensionPixelSize(statusId) : dp(24);
            if (Build.VERSION.SDK_INT >= 29 && display.getCutout() != null) {
                var cutout = display.getCutout();
                top = Math.max(top, cutout.getSafeInsetTop());
                lateral = Math.max(lateral, Math.max(cutout.getSafeInsetLeft(), cutout.getSafeInsetRight()));
                bottom = Math.max(bottom, cutout.getSafeInsetBottom());
            }
            result = new Rect(lateral, top, full.x - lateral, full.y - bottom);
        }
        if (result.width() > dp(16) && result.height() > dp(16)) result.inset(dp(8), dp(8));
        return result;
    }

    private int dp(float dp) {
        return Math.round(dp * context.getResources().getDisplayMetrics().density);
    }

    private final class Drag implements View.OnTouchListener {
        private final int slop = ViewConfiguration.get(context).getScaledTouchSlop();
        private float startX, startY;
        private int originX, originY;
        private boolean dragging;

        @Override public boolean onTouch(View view, MotionEvent event) {
            switch (event.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    startX = event.getRawX();
                    startY = event.getRawY();
                    originX = params.x;
                    originY = params.y;
                    dragging = false;
                    view.setPressed(true);
                    return true;
                case MotionEvent.ACTION_MOVE:
                    float dx = event.getRawX() - startX;
                    float dy = event.getRawY() - startY;
                    if (!dragging && dx * dx + dy * dy <= slop * slop) return true;
                    dragging = true;
                    view.setPressed(false);
                    if (!attached) return true;
                    int xMax = Math.max(safe.left, safe.right - params.width);
                    int yMax = Math.max(safe.top, safe.bottom - params.height);
                    params.x = Math.max(safe.left, Math.min(xMax, originX + Math.round(dx)));
                    params.y = Math.max(safe.top, Math.min(yMax, originY + Math.round(dy)));
                    if (xMax > safe.left) anchoredX = (float) (params.x - safe.left) / (xMax - safe.left);
                    if (yMax > safe.top) anchoredY = (float) (params.y - safe.top) / (yMax - safe.top);
                    try {
                        wm.updateViewLayout(frame, params);
                    } catch (RuntimeException error) {
                        hide();
                        Log.w(TAG, "Could not move timer overlay", error);
                    }
                    return true;
                case MotionEvent.ACTION_UP:
                    view.setPressed(false);
                    if (!dragging && attached) view.performClick();
                    return true;
                case MotionEvent.ACTION_CANCEL:
                    view.setPressed(false);
                    return true;
                default:
                    return true;
            }
        }
    }

    private static final class Dial extends View {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private long seconds;
        private int color;

        Dial(Context context) { super(context); }

        void setTime(long seconds, int color) {
            this.seconds = seconds;
            this.color = color;
            invalidate();
        }

        @Override protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            int save = canvas.save();
            canvas.scale(getWidth() / 26f, getHeight() / 26f);
            paint.setColor(RULE);
            paint.setStyle(Paint.Style.STROKE);
            paint.setStrokeWidth(1.15f);
            canvas.drawCircle(13f, 13f, 11f, paint);
            paint.setStrokeCap(Paint.Cap.ROUND);
            for (int i = 0; i < 4; i++) {
                canvas.drawLine(13f, 4f, 13f, 6f, paint);
                canvas.rotate(90f, 13f, 13f);
            }
            paint.setColor(color);
            paint.setStrokeWidth(1.65f);
            canvas.rotate((seconds % 60) * 6f, 13f, 13f);
            canvas.drawLine(13f, 14f, 13f, 7f, paint);
            paint.setStyle(Paint.Style.FILL);
            canvas.drawCircle(13f, 13f, 1.35f, paint);
            paint.setStrokeCap(Paint.Cap.BUTT);
            canvas.restoreToCount(save);
        }
    }
}
