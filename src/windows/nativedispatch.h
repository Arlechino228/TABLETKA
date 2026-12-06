#pragma once

#include <QMetaObject>
#include <mutex>
#include <utility>

// A native callback can outlive its registration. Only enqueue Qt work while
// the receiver still exists, and let Qt discard queued work on destruction.
template <typename Receiver>
class NativeDispatch
{
public:
    explicit NativeDispatch(Receiver *receiver) : m_receiver(receiver) {}

    template <typename Callback>
    void post(Callback callback)
    {
        const std::lock_guard lock(m_mutex);
        if (m_receiver)
            QMetaObject::invokeMethod(m_receiver, [receiver = m_receiver, callback = std::move(callback)] {
                callback(receiver);
            }, Qt::QueuedConnection);
    }

    void close()
    {
        const std::lock_guard lock(m_mutex);
        m_receiver = nullptr;
    }

private:
    std::mutex m_mutex;
    Receiver *m_receiver;
};
