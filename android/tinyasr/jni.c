// Between Tiny.kt and src/lib.rs. Text goes over as UTF-8 bytes.
#include <jni.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

typedef struct Voice Voice;
Voice *voice_open(const char *asr, const char *vad, const float *first, size_t n, size_t threads);
char *voice_hear(Voice *voice, const float *sound, size_t n, bool live);
char *voice_finish(Voice *voice);
void voice_names(Voice *voice, const char *names);
void voice_forget(Voice *voice);
void voice_close(Voice *voice);
void voice_free_text(char *text);

#define NAME(f) Java_com_pl_shop_management_TinyLib_##f
#define VOICE(p) ((Voice *)(intptr_t)(p))

static jbyteArray give(JNIEnv *env, char *text) {
    if (text == NULL) return NULL;
    jsize n = (jsize)strlen(text);
    jbyteArray out = (*env)->NewByteArray(env, n);
    if (out != NULL) (*env)->SetByteArrayRegion(env, out, 0, n, (const jbyte *)text);
    voice_free_text(text);
    return out;
}

JNIEXPORT jlong JNICALL NAME(open)(JNIEnv *env, jclass c, jstring asr, jstring vad, jfloatArray first, jint threads) {
    const char *a = (*env)->GetStringUTFChars(env, asr, NULL);
    const char *v = (*env)->GetStringUTFChars(env, vad, NULL);
    jfloat *f = (*env)->GetFloatArrayElements(env, first, NULL);
    Voice *voice = a && v && f ? voice_open(a, v, f, (size_t)(*env)->GetArrayLength(env, first), (size_t)threads) : NULL;
    if (f) (*env)->ReleaseFloatArrayElements(env, first, f, JNI_ABORT);
    if (v) (*env)->ReleaseStringUTFChars(env, vad, v);
    if (a) (*env)->ReleaseStringUTFChars(env, asr, a);
    return (jlong)(intptr_t)voice;
}

JNIEXPORT jbyteArray JNICALL NAME(hear)(JNIEnv *env, jclass c, jlong voice, jfloatArray sound, jboolean live) {
    jfloat *s = (*env)->GetFloatArrayElements(env, sound, NULL);
    if (s == NULL) return NULL;
    char *text = voice_hear(VOICE(voice), s, (size_t)(*env)->GetArrayLength(env, sound), live);
    (*env)->ReleaseFloatArrayElements(env, sound, s, JNI_ABORT);
    return give(env, text);
}

JNIEXPORT jbyteArray JNICALL NAME(finish)(JNIEnv *env, jclass c, jlong voice) {
    return give(env, voice_finish(VOICE(voice)));
}

// UTF-8 bytes that end in a NUL: Java's own strings write some letters differently.
JNIEXPORT void JNICALL NAME(names)(JNIEnv *env, jclass c, jlong voice, jbyteArray names) {
    jbyte *n = (*env)->GetByteArrayElements(env, names, NULL);
    if (n == NULL) return;
    voice_names(VOICE(voice), (const char *)n);
    (*env)->ReleaseByteArrayElements(env, names, n, JNI_ABORT);
}

JNIEXPORT void JNICALL NAME(forget)(JNIEnv *env, jclass c, jlong voice) { voice_forget(VOICE(voice)); }

JNIEXPORT void JNICALL NAME(close)(JNIEnv *env, jclass c, jlong voice) { voice_close(VOICE(voice)); }
