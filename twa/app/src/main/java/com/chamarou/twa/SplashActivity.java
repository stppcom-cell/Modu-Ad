package com.chamarou.twa;

import android.widget.ImageView;

import com.google.androidbrowserhelper.trusted.LauncherActivity;

/** 앱 안에 든 시작 그림(res/drawable-nodpi/splash.webp)을 화면에 꽉 차게 보여줘요. */
public class SplashActivity extends LauncherActivity {
    @Override
    protected ImageView.ScaleType getSplashImageScaleType() {
        return ImageView.ScaleType.CENTER_CROP;
    }
}
