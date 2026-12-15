#pragma once
enum class State { Active, Idle, Hidden, Gaming, Recovery };
enum class Profile { Quality, Balanced, Saver, Gaming };
struct PerformanceManager {
    bool peek=false, concealed=false;
    State state = State::Idle;
    Profile profile = Profile::Balanced;
    static constexpr bool sleeping(State s) { return s == State::Hidden || s == State::Gaming; }
    void update(bool hidden, bool fullscreen, bool active) {
        state = hidden ? State::Hidden : fullscreen ? State::Gaming :
            sleeping(state) ? State::Recovery : active ? State::Active : State::Idle;
    }
    enum class Mode { CompactIdle, CompactAnimated, AudioReactive, WeatherAnimated, Expanded, SettingsActive, Hidden, Gaming, DeepSleep, Recovery, Peek };
    Mode mode(bool settings,bool music,bool weather,bool character,bool deep) const {
        if(sleeping(state) && deep) return Mode::DeepSleep;
        if(concealed) return Mode::Hidden;
        if(peek && state!=State::Gaming) return Mode::Peek;
        if(state==State::Hidden) return Mode::Hidden;
        if(state==State::Gaming) return Mode::Gaming;
        if(state==State::Recovery) return Mode::Recovery;
        if(settings) return Mode::SettingsActive;
        if(state==State::Active) return Mode::Expanded;
        if(music) return Mode::AudioReactive;
        if(weather) return Mode::WeatherAnimated;
        return character ? Mode::CompactAnimated : Mode::CompactIdle;
    }
    int effectLimit(bool pauseGaming) const {
        if(sleeping(state) || concealed) return 0;
        if(peek) return 12;
        switch(profile){
        case Profile::Quality: return 60;
        case Profile::Balanced: return 60;
        case Profile::Saver: return 20;
        case Profile::Gaming: return pauseGaming ? 0 : 30;
        }
        return 0;
    }
    bool animate() const {
        return !concealed && !sleeping(state) && profile != Profile::Gaming &&
            (profile != Profile::Saver || state == State::Active);
    }
};
