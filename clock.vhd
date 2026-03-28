library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity clock_divider is
    Port ( 
        clk_in  : in  STD_LOGIC; -- Basys3 100 MHz
        clk_1mhz : out STD_LOGIC; -- LCD için 1 MHz
        clk_blink : out STD_LOGIC -- LED/Buzzer blink efektleri için (~2 Hz)
    );
end clock_divider;

architecture Behavioral of clock_divider is
    -- 1 MHz için Sayaç (100 MHz / 100 = 1 MHz -> Yarým periyot 50)
    signal count_1mhz : integer range 0 to 100 := 0;
    signal temp_1mhz : std_logic := '0';

    -- Blink için Sayaç (100 MHz / 2 Hz = 50.000.000 -> Yarým periyot 25.000.000)
    signal count_blink : integer range 0 to 25000000 := 0;
    signal temp_blink : std_logic := '0';
begin

    process(clk_in)
    begin
        if rising_edge(clk_in) then
            -- 1 MHz Üretimi
            if count_1mhz = 49 then -- 0'dan 49'a 50 adým
                temp_1mhz <= not temp_1mhz;
                count_1mhz <= 0;
            else
                count_1mhz <= count_1mhz + 1;
            end if;

            -- Blink Sinyali Üretimi
            if count_blink = 24999999 then 
                temp_blink <= not temp_blink;
                count_blink <= 0;
            else
                count_blink <= count_blink + 1;
            end if;
        end if;
    end process;
    
    clk_1mhz <= temp_1mhz;
    clk_blink <= temp_blink;

end Behavioral;