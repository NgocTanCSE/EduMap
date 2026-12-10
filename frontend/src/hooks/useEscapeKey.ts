import { useEffect } from "react";

export function useEscapeKey(active: boolean, onEscape: () => void) {
    useEffect(() => {
        if (!active || typeof document === "undefined")
            return;
        const onKeyDown = (event: KeyboardEvent) => {
            if (event.key === "Escape")
                onEscape();
        };
        document.addEventListener("keydown", onKeyDown);
        const previous = document.body.style.overflow;
        document.body.style.overflow = "hidden";
        return () => {
            document.removeEventListener("keydown", onKeyDown);
            document.body.style.overflow = previous;
        };
    }, [active, onEscape]);
}

export default useEscapeKey;
