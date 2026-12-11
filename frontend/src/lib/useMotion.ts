"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { useEffect, useRef, useState } from "react";

export function useReducedMotion(): boolean {
    const [reduced, setReduced] = useState(false);
    useEffect(() => {
        if (typeof window === "undefined")
            return;
        const mq = window.matchMedia("(prefers-reduced-motion: reduce)");
        setReduced(mq.matches);
        const onChange = () => setReduced(mq.matches);
        mq.addEventListener("change", onChange);
        return () => mq.removeEventListener("change", onChange);
    }, []);
    return reduced;
}

export function useInViewOnce<T extends HTMLElement>(amount = 0.25) {
    const ref = useRef<T | null>(null);
    const [inView, setInView] = useState(false);
    useEffect(() => {
        const node = ref.current;
        if (!node || typeof IntersectionObserver === "undefined")
            return;
        const observer = new IntersectionObserver(
            (entries) => {
                for (const entry of entries) {
                    if (entry.isIntersecting) {
                        setInView(true);
                        observer.disconnect();
                        break;
                    }
                }
            },
            { threshold: amount }
        );
        observer.observe(node);
        return () => observer.disconnect();
    }, [amount]);
    return { ref, inView };
}

export function useCountUp(target: number, durationMs = 900, enabled = true) {
    const reduced = useReducedMotion();
    const [value, setValue] = useState(reduced || !enabled ? target : 0);
    const frame = useRef<number | null>(null);
    useEffect(() => {
        if (reduced || !enabled) {
            setValue(target);
            return;
        }
        const start = performance.now();
        const from = 0;
        const tick = (now: number) => {
            const progress = Math.min((now - start) / durationMs, 1);
            const eased = 1 - Math.pow(1 - progress, 3);
            setValue(Math.round(from + (target - from) * eased));
            if (progress < 1) {
                frame.current = requestAnimationFrame(tick);
            }
        };
        frame.current = requestAnimationFrame(tick);
        return () => {
            if (frame.current !== null)
                cancelAnimationFrame(frame.current);
        };
    }, [target, durationMs, reduced, enabled]);
    return value;
}
