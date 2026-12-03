import React from 'react';

interface RiCLogoProps {
  size?: number;
}

/**
 * Custom RiC (Recall in Context) brand mark matching the macOS AppIcon:
 * soft blush squircle (#FDF0F6), dark plum rounded RiC (#554049), and #F177AF accent dot.
 */
export const RiCLogo: React.FC<RiCLogoProps> = ({ size = 34 }) => {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 64 64"
      fill="none"
      xmlns="http://www.w3.org/2000/svg"
      aria-hidden="true"
    >
      <rect x="2" y="2" width="60" height="60" rx="16" fill="#FDF0F6" />
      <rect
        x="2.5"
        y="2.5"
        width="59"
        height="59"
        rx="15.5"
        stroke="rgba(85, 64, 73, 0.12)"
        strokeWidth="1"
      />

      {/* Rounded R */}
      <path
        d="M15.5 41.5V23.5C15.5 22.95 15.95 22.5 16.5 22.5H22.2C25.9 22.5 28.4 24.7 28.4 28.1C28.4 30.8 26.8 32.7 24.3 33.4L28.5 41.5"
        stroke="#554049"
        strokeWidth="4.4"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <path
        d="M15.8 33.4H22.2"
        stroke="#554049"
        strokeWidth="4.4"
        strokeLinecap="round"
      />

      {/* i stem + #F177AF dot */}
      <circle cx="34.2" cy="21.4" r="3.1" fill="#F177AF" />
      <path
        d="M34.2 29.4V41.5"
        stroke="#554049"
        strokeWidth="4.4"
        strokeLinecap="round"
      />

      {/* Rounded C */}
      <path
        d="M50.5 26.2C49.1 24.1 46.8 22.8 44.1 22.8C39.6 22.8 38.6 26.8 38.6 32C38.6 37.2 39.6 41.2 44.1 41.2C46.8 41.2 49.1 39.9 50.5 37.8"
        stroke="#554049"
        strokeWidth="4.4"
        strokeLinecap="round"
      />
    </svg>
  );
};
